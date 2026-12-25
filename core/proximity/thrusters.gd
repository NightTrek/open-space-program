extends RefCounted

const Vehicle = preload("res://core/flight/vehicle.gd")
const Frame = preload("res://core/proximity/frame.gd")
const Port = preload("res://core/proximity/port.gd")


# A stopping-distance controller, with less than full authority assigned to
# the approach profile so radial alignment can be corrected concurrently.
static func _speeds(q: Dictionary, run: Dictionary, f: Dictionary, limit: float) -> Array:
	if run.mode == "brake":
		return [0.0, 0.0]
	var descent := minf(0.5 * f.speed_mps, f.range_m / maxf(f.dwell_s, Vehicle.DT))
	var final := sqrt(descent * descent + 1.1 * limit * maxf(0, q.axial_m - f.range_m))
	var corridor := sqrt(0.8 * 0.8 + 1.1 * limit * maxf(0, q.axial_m - 50.0))
	var vz := -minf(final, corridor)
	if run.missed or run.inhibited:
		# Retrace the port normal until outward of the engagement volume.
		vz = sqrt(1.1 * limit * maxf(f.range_m, 2.0 * f.range_m - q.axial_m))
	var vy := -signf(q.lateral_m) * minf(0.3 * absf(q.lateral_m), sqrt(limit * absf(q.lateral_m)))
	return [vz, vy]


# Translate requested accelerations from the rotating target frame into the
# chaser's own thrust axes. Vehicle._step integrates the actual mass flow,
# thrust and gravity for every physics tick, including tank depletion.
static func fire(a, b, q: Dictionary, run: Dictionary, f: Dictionary) -> void:
	var s: Dictionary = a.state
	var limit := Port.capacity(a, f)
	s.throttle = 0.0
	if limit <= 0.0 or run.mode == "coast":
		return
	var z: float = -run.inward_mps2
	var y: float = run.radial_mps2
	if run.mode in ["guide", "brake"]:
		var goal := _speeds(q, run, f, limit)
		var drift := Frame.drift(a, b, q, run.side, f.reach_m)
		var tau := Vehicle.DT if run.mode == "brake" else 1.0
		y = clampf((goal[1] - q.lateral_mps) / tau - drift[1], -0.9 * limit, 0.9 * limit)
		var spare := sqrt(maxf(0, limit * limit - y * y))
		z = clampf((goal[0] - q.axial_mps) / tau - drift[0], -spare, spare)
	var magnitude := minf(limit, sqrt(y * y + z * z))
	if magnitude > 0.0:
		var local: float = atan2(run.side * z, y) - (s.angle_rad - b.state.angle_rad)
		s.pitch_deg = rad_to_deg(local)
		s.throttle = minf(1.0, magnitude * s.mass_kg / s.design.stages[s.stage].thrust_n)


static func integrate(ship) -> void:
	var remaining := Vehicle.DT
	while remaining > 0.0 and ship.state.phase not in Vehicle.TERMINAL:
		remaining = ship._step(remaining)
	ship.state.tick += 1


# Skip quiet intervals only when even the sum of both surface gravities
# cannot close the remaining centre-to-centre distance to the port sphere.
static func quiet_ticks(a, b, remaining: int, f: Dictionary) -> int:
	if remaining <= 1 or a.state.altitude_m < Vehicle.ATMOSPHERE_M or b.state.altitude_m < Vehicle.ATMOSPHERE_M:
		return 1
	var d := Frame.Geometry.relative(a, b)
	var travel: float = d.distance_m - f.reach_m - f.range_m
	if travel <= 0.0:
		return 1
	var speed: float = d.relative_mps
	var bound := 2.0 * Vehicle.MU / (Vehicle.RADIUS * Vehicle.RADIUS)
	var time := 2.0 * travel / (speed + sqrt(speed * speed + 2.0 * bound * travel))
	return clampi(floori(time * Vehicle.HZ), 1, remaining)
