extends RefCounted
## Planar local vertical and horizontal coordinates, in metres and seconds.
## x is along the target tangent, y is radial. Port axial z points outward
## from the chosen face. Derivatives include rotation of the target frame.

const Vehicle = preload("res://core/flight/vehicle.gd")
const Geometry = preload("res://core/navigation/geometry.gd")
const R := Vehicle.RADIUS
const MU := Vehicle.MU


static func measure(a, b, side: float, reach: float) -> Dictionary:
	var relative := Geometry.relative(a, b)
	var x: float = relative.tangential_m
	var y: float = relative.radial_m
	var radius: float = R + b.state.altitude_m
	var omega: float = b.state.horizontal_mps / radius
	var z := side * x - reach
	var vz: float = side * (relative.tangential_mps - omega * y)
	var vy: float = relative.radial_mps + omega * x
	var distance := sqrt(z * z + y * y)
	return {"axial_m": z, "lateral_m": y, "axial_mps": vz, "lateral_mps": vy,
		"range_m": distance, "relative_mps": sqrt(vz * vz + vy * vy),
		"closing_mps": -(z * vz + y * vy) / distance if distance > 0 else 0.0}


# Difference in the two central accelerations plus Coriolis, centrifugal
# and Euler terms. This feed-forward estimate is used only for targeting.
static func drift(a, b, q: Dictionary, side: float, reach: float) -> Array:
	var x: float = side * (q.axial_m + reach)
	var y: float = q.lateral_m
	var r: float = R + b.state.altitude_m
	var omega: float = b.state.horizontal_mps / r
	var rate: float = -2.0 * omega * b.state.vertical_mps / r
	var k := MU / pow(R + a.state.altitude_m, 3)
	var east: float = (omega * omega - k) * x - 2.0 * omega * q.lateral_mps - rate * y
	var up: float = MU / (r * r) - k * (r + y) + 2.0 * omega * side * q.axial_mps + omega * omega * y + rate * x
	return [side * east, up]


static func _place(s: Dictionary, radius: float, angle: float, up: float, east: float) -> void:
	s.altitude_m = radius - R
	s.max_altitude_m = maxf(s.altitude_m, s.max_altitude_m)
	s.angle_rad = angle
	s.vertical_mps = up
	s.horizontal_mps = east


# Propagate the barycentre in Vela's gravity. Reconstruct the two individual
# states about it from the coupler's desired separation and velocity. This
# preserves both total linear momentum and each ship's accumulated turns.
static func joint(a, b, x: float, y: float, dx: float, dy: float, ticks: int) -> void:
	var s: Dictionary = a.state
	var t: Dictionary = b.state
	var mass: float = s.mass_kg + t.mass_kg
	var fraction: float = s.mass_kg / mass
	var d := Geometry.relative(a, b)
	var cx: float = fraction * d.tangential_m
	var cy: float = R + t.altitude_m + fraction * d.radial_m
	var vx: float = t.horizontal_mps + fraction * d.tangential_mps
	var vy: float = t.vertical_mps + fraction * d.radial_mps
	var beta := atan2(cx, cy)
	var turns := roundf((s.angle_rad - t.angle_rad) / TAU)
	var centre := Vehicle.new()
	centre.configure({"payload_kg": mass, "stages": []})
	_place(centre.state, sqrt(cx * cx + cy * cy), t.angle_rad + beta,
		vy * cos(beta) + vx * sin(beta), vx * cos(beta) - vy * sin(beta))
	centre.command("coast")
	centre.advance(float(ticks) / Vehicle.HZ)
	var c := centre.state

	# The target-local basis is offset from the barycentric basis by beta.
	# Differentiate this angular offset to retain each port's rotation.
	var radius: float = R + c.altitude_m
	beta = asin(fraction * x / radius)
	var dbeta: float = fraction * (dx - x * c.vertical_mps / radius) / (radius * cos(beta))
	var rt := radius * cos(beta) - fraction * y
	var ut: float = c.vertical_mps * cos(beta) - radius * sin(beta) * dbeta - fraction * dy
	var omega: float = c.horizontal_mps / radius - dbeta
	_place(t, rt, c.angle_rad - beta, ut, omega * rt)
	var angle := atan2(x, rt + y)
	var east := omega * (rt + y) + dx
	var up := ut + dy - omega * x
	_place(s, sqrt(x * x + pow(rt + y, 2)), t.angle_rad + angle + turns * TAU,
		up * cos(angle) + east * sin(angle), east * cos(angle) - up * sin(angle))
	if dx == 0.0 and dy == 0.0:
		# A rigid offset has its highest radius at barycentric apoapsis.
		var high := sqrt(pow(R + c.max_altitude_m, 2) - pow(fraction * x, 2)) - fraction * y
		t.max_altitude_m = maxf(t.max_altitude_m, high - R)
		s.max_altitude_m = maxf(s.max_altitude_m, sqrt(x * x + pow(high + y, 2)) - R)
	s.tick += ticks
	t.tick += ticks


# A long orbit may contain hundreds of thousands of complete turns.
# Verify the stored local joint against each world pose directly, without
# subtracting two large angles and projecting the lost bits into metres.
static func joint_matches(a, b, x: float, y: float) -> bool:
	var s: Dictionary = a.state
	var t: Dictionary = b.state
	var rt: float = R + t.altitude_m
	var phi := atan2(x, rt + y)
	var turns := roundf((s.angle_rad - t.angle_rad) / TAU)
	var expected: float = t.angle_rad + phi + turns * TAU
	if absf(s.angle_rad - expected) > maxf(1e-14, 8e-16 * absf(expected)):
		return false
	if absf(R + s.altitude_m - sqrt(x * x + pow(rt + y, 2))) > 1e-7:
		return false
	var omega: float = t.horizontal_mps / rt
	var up: float = t.vertical_mps - omega * x
	var east := omega * (rt + y)
	return absf(s.vertical_mps - up * cos(phi) - east * sin(phi)) <= 1e-7 and (
		absf(s.horizontal_mps - east * cos(phi) + up * sin(phi)) <= 1e-7)


static func locked_pose(run: Dictionary) -> Dictionary:
	return {"axial_m": run.locked_z, "lateral_m": run.locked_y,
		"axial_mps": 0.0, "lateral_mps": 0.0, "relative_mps": 0.0, "closing_mps": 0.0,
		"range_m": sqrt(run.locked_z * run.locked_z + run.locked_y * run.locked_y)}


# Equal and opposite spring impulses, without a position correction.
static func release(a, b, side: float, speed: float) -> void:
	var s: Dictionary = a.state
	var t: Dictionary = b.state
	var fraction: float = s.mass_kg / (s.mass_kg + t.mass_kg)
	var angle: float = s.angle_rad - t.angle_rad
	s.horizontal_mps += side * speed * (1.0 - fraction) * cos(angle)
	s.vertical_mps += side * speed * (1.0 - fraction) * sin(angle)
	t.horizontal_mps -= side * speed * fraction
