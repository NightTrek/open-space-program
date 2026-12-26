extends RefCounted
## Flight equations and feedback for an optional prograde orbital launch.
## Resolve from an actual rigid-body reading. No force is injected by guidance.

const F = preload("res://core/rigid/frame.gd")
const Catalog = preload("res://core/parts/catalog.gd")


# Engine authority uses the current nozzle arm about the moving mass centre.
# Steering authority falls with spool. The ideal burn estimate uses rated flow.
static func performance(s: Dictionary) -> Dictionary:
	var thrust := 0.0
	var flow := 0.0
	var torque := 0.0
	var wheels := 0.0
	var solid := false
	for row in s.parts:
		if not row.enabled:
			continue
		var d := Catalog.get_part(row.part_id)
		if d.is_empty():
			continue
		wheels += d.specs.get("torque_nm", 0.0)
		if row.lit and d.engine:
			if d.propellant == "solid" and row.fuel_kg == 0.0:
				continue
			var point := F.add(row.p_m, F.rotate(row.q, F.array(d.engine.point_m)))
			var p := Catalog.performance(d, s.pressure_pa, 1.0, s.mach, s.density_kg_m3)
			var fired: float = p.thrust_n * row.spool
			torque += absf(s.com_m[1] - point[1]) * fired * sin(d.engine.gimbal_rad)
			thrust += p.thrust_n
			flow += p.flow_kg_s
			solid = solid or d.propellant == "solid"
	return {"force": thrust, "flow": flow, "torque": torque + wheels,
		"accel": thrust / s.mass_kg, "solid": solid}


# Estimate the tangential impulse from the angular momentum deficit. The
# mean burn radius weights the faster, lighter end of the powered arc.
static func flight(s: Dictionary, target_m: float, normal: Array, perf: Dictionary) -> Dictionary:
	var mu: float = s.environment.mu
	var r: float = s.environment.radius_m + s.altitude_m
	var rt: float = s.environment.radius_m + target_m
	var up := F.scale(s.position_m, 1.0 / r)
	var tangent := F.cross(normal, up)
	if F.norm(tangent) > 0.0:
		tangent = F.scale(tangent, 1.0 / F.norm(tangent))
	var v := F.dot(s.velocity_mps, tangent)
	var u: float = s.vertical_mps
	var g := mu / (r * r) - v * v / r
	var h := rt - r
	var dv := (sqrt(mu * rt) - v * r) / ((r + 2.0 * rt) / 3.0)
	var span := 0.0
	if perf.flow > 0.0 and perf.force > 0.0:
		span = s.mass_kg / perf.flow * (1.0 - exp(-maxf(0.0, dv) * perf.flow / perf.force))
	return {"r": r, "rt": rt, "u": u, "v": v, "h": h, "up": up, "east": tangent,
		"mu": mu, "g": g, "dv": dv, "span": span, "circular": sqrt(mu / r)}


static func aim(f: Dictionary, angle: float) -> Array:
	return F.add(F.scale(f.up, cos(angle)), f.east, sin(angle))


# Smoothly lean east as the vehicle gains height. The reference turn was
# tuned against Spire's sea-level thrust, propellant and frontal area.
static func turn(f: Dictionary, altitude: float, target_m: float) -> Array:
	var scale := 15500.0 * pow(target_m / 150000.0, 1.20)
	var angle := atan(pow(maxf(0.0, altitude - 400.0) / scale, 0.675))
	return aim(f, angle * smoothstep(400.0, 1500.0, altitude))


# From energy and angular momentum, predict radial speed for a future
# ballistic apex at ra. Subtract the effect of continuing transverse thrust.
static func hold_apogee(f: Dictionary, target_m: float, perf: Dictionary) -> Array:
	var ra: float = f.rt + 0.002 * target_m
	var offset: float = maxf(0.0, 1.0 - f.r * f.r / (ra * ra))
	var desired := sqrt(maxf(0.0, 2.0 * f.mu * (1.0 / f.r - 1.0 / ra) - f.v * f.v * offset))
	var radial: float = (desired - f.u) / 12.0 - f.v * offset * perf.accel / maxf(desired, 1.0)
	return aim(f, acos(clampf(radial / perf.accel, -0.5, 0.68)))


# A quartic radius profile ends at the target with zero radial speed and
# acceleration. Near burnout, taper the radial-rate correction instead of
# dividing the last noisy height residual by a vanishing time squared.
static func insert(f: Dictionary, perf: Dictionary) -> Array:
	var t := maxf(f.span, 0.1)
	var radial: float = f.g + 12.0 * f.h / (t * t) - 6.0 * f.u / t
	if t < 6.0:
		radial = f.g - 3.0 * f.u * smoothstep(0.35, 1.8, t) / t
	return aim(f, acos(clampf(radial / perf.accel, -0.8, 0.8)))


# Work in body axes. The controller damps rate, corrects pointing error and
# offsets the measured disturbance after removing the previous stick input.
static func steer(s: Dictionary, target: Array, perf: Dictionary) -> Dictionary:
	var desired := F.rotate(F.conjugate(s.attitude_q), target)
	var axis := [desired[2], 0.0, -desired[0]]
	var distance := F.norm(axis)
	var angle := atan2(distance, desired[1])
	var factor := angle / distance if distance > 0.0 else 0.0
	var turn := F.scale(axis, factor)
	var torque: float = perf.torque
	var gain := minf(3.2, s.hz * 0.25)
	var stick := [0.0, 0.0, 0.0]
	if torque > 0.0:
		for i in [0, 2]:
			var accel: float = gain * gain * turn[i] - 2.0 * gain * s.angular_rps[i]
			var last: float = s.controls.pitch if i == 0 else -s.controls.yaw
			var other: float = s.torque_nm[i] - torque * last
			stick[i] = (accel * s.inertia_kg_m2[i] - 0.96 * other) / torque
	# A gimbal has one cone of travel. Preserve the requested torque
	# direction when both axes saturate during an off-axis pitch-over.
	var scale := maxf(1.0, F.norm(stick))
	return {"angle": angle, "spin": F.norm(s.angular_rps), "pitch": stick[0] / scale, "yaw": -stick[2] / scale}
