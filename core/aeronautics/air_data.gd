extends RefCounted
## Current atmosphere and forces are observations from the installed
## rigid assembly. Nothing in this layer drives the aircraft.
const Craft = preload("res://core/rigid/craft.gd")
const Runway = preload("res://core/aeronautics/runway.gd")
const F = Craft.F


## Locate the maximum of the solver's smooth lift curve. Moving the
## neutral reference to peak lift does not impose a stall event.
static func _peak(surface) -> Dictionary:
	var slope: float = surface.cl_alpha
	var cap: float = surface.cl_max
	if slope <= 0.0 or cap <= 0.0:
		return {"angle": 0.0, "cl": 0.0}
	var low := 0.0
	var high := PI * 0.5
	for i in 32:
		var a := 0.5 * (low + high)
		var ratio := a * slope / cap
		if 2.0 * a * tan(a) * (1.0 + ratio ** 4) < 1.0:
			low = a
		else:
			high = a
	return {"angle": high, "cl": high * slope * cos(high) ** 2 / sqrt(sqrt(1.0 + (high * slope / cap) ** 4))}


static func profile(craft: Craft) -> Dictionary:
	var out := {"area_m2": 0.0, "slope_m2": 0.0, "peak_m2": 0.0, "peak_rad": 0.0,
		"controls": {"pitch": [], "roll": [], "yaw": [], "flap": []}, "wheels": []}
	for member in craft._layout.members:
		if member.gear:
			out.wheels.append(member.r.id)
		for foil in member.surfaces:
			var kind: String = foil.control
			if member.r.enabled and foil.deflect_rad != 0.0:
				if kind == "elevon":
					out.controls.roll.append(member.r.id)
					out.controls.pitch.append(member.r.id)
				elif out.controls.has(kind):
					out.controls[kind].append(member.r.id)
			if kind not in ["", "roll", "flap", "elevon"]:
				continue
			var area: float = foil.area_m2 * absf(foil.normal.z)
			var peak := _peak(foil)
			out.area_m2 += area
			out.slope_m2 += area * foil.cl_alpha
			out.peak_m2 += area * peak.cl
			out.peak_rad += area * peak.angle
	if out.area_m2 > 0.0:
		out.peak_rad /= out.area_m2
	return out


static func sample(craft: Craft, site: Dictionary, wing: Dictionary) -> Dictionary:
	var s := craft.state
	var observation := Runway.read(s, site, craft.solved_epoch_s())
	var back := F.conjugate(s.attitude_q)
	var up := F.rotate(back, observation.up)
	var body_up := F.vector(up).normalized()
	var air := Craft.O.sample(s)
	var v: Vector3 = air.flow
	var dir := v.normalized()
	var omega := F.add(s.angular_rps, F.rotate(back, s.environment.rotation_rps), -1.0)
	var relative := F.add(s.velocity_mps, F.cross(s.environment.rotation_rps, s.position_m), -1.0)
	var wind_vertical := F.dot(observation.up, s.environment.wind_mps)
	var g: float = s.environment.mu / F.dot(s.position_m, s.position_m)
	var support: float = air.rho * wing.peak_m2
	var weight: float = g * s.mass_kg
	var gap: float = s.altitude_m + craft.clearance(body_up)
	var lift_axis := Vector3.RIGHT.cross(dir).normalized()
	var aero := F.vector(s.aero_body_n)
	var drag := -aero.dot(dir)
	var lift := aero.dot(lift_axis)
	var clearance := INF
	for id in wing.wheels:
		var leg: Dictionary = craft._rows[id]
		clearance = minf(clearance, s.altitude_m + body_up.dot(leg.contacts[0] - craft._mass.at))
	observation.merge({"air": air, "airspeed_mps": air.speed, "ground_relative": relative,
		"alpha": atan2(-v.z, v.y), "beta": asin(clampf(dir.x, -1.0, 1.0)), "omega": omega,
		"pitch": asin(clampf(up[1], -1.0, 1.0)), "bank": atan2(-up[0], up[2]),
		"gamma": asin(clampf(body_up.dot(dir), -1.0, 1.0)), "g": g, "weight_n": weight,
		"wind_vertical_mps": wind_vertical, "lift_n": lift, "drag_n": drag, "clearance_m": gap,
		"wheel_gap_m": clearance if is_finite(clearance) else null,
		"wing_speed_mps": sqrt(2.0 * weight / support) if support > 0.0 else 0.0,
		"on_ground": s.contact_count > 0 or s.phase in ["secured", "runway", "pad"]})
	return observation
