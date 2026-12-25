extends RefCounted
const F = preload("res://core/rigid/frame.gd")
const Flight = preload("res://core/flight/vehicle.gd")
const Escape = preload("res://core/flight/escape.gd")
const DEFAULTS := {"mu": Flight.MU, "radius_m": Flight.RADIUS, "density_kg_m3": 1.225,
	"pressure_pa": 101325.0, "wind_mps": F.ZERO, "rotation_rps": F.ZERO,
	"sound_mps": 340.3, "surface": true}


static func environment(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var e := DEFAULTS.duplicate(true)
	e.merge(raw, true)
	if e.size() != DEFAULTS.size() or not e.surface is bool:
		return {}
	for key in ["mu", "density_kg_m3", "pressure_pa", "radius_m", "sound_mps"]:
		if not F.number(e[key]) or e[key] < 0:
			return {}
	if e.radius_m == 0 or e.sound_mps == 0 or not F.valid(e.wind_mps) or not F.valid(e.rotation_rps):
		return {}
	return e.duplicate(true)


# An airless body's geometric surface, plus vessel clearance, is the
# handoff to contact integration. Only actual gas needs an entry limit.
static func boundary(environment_data: Dictionary, reach := 0.0) -> float:
	var gas: bool = environment_data.density_kg_m3 > 0.0 or environment_data.pressure_pa > 0.0
	return maxf(Flight.ATMOSPHERE_M if gas else 0.0, reach if environment_data.surface else 0.0)


static func gravity(p: Array, mu: float) -> Array:
	var r := F.norm(p)
	return F.scale(p, -mu / (r * r * r)) if r > 0 else F.ZERO


static func sample(s: Dictionary) -> Dictionary:
	var e: Dictionary = s.environment
	var r := F.norm(s.position_m)
	var air := F.add(F.cross(e.rotation_rps, s.position_m), e.wind_mps)
	var relative := F.add(s.velocity_mps, air, -1.0)
	var speed := F.norm(relative)
	var fraction := Flight.density(r - e.radius_m) / 1.225
	var rho: float = e.density_kg_m3 * fraction
	return {"rho": rho, "pressure": fraction * e.pressure_pa, "speed": speed,
		"mach": speed / e.sound_mps, "dynamic": 0.5 * rho * speed * speed,
		"flow": F.vector(F.rotate(F.conjugate(s.attitude_q), relative))}


static func elements(p: Array, v: Array, env: Dictionary) -> Dictionary:
	var mu: float = env.mu
	var r := F.norm(p)
	var vv := F.dot(v, v)
	var vr := F.dot(p, v) / r if r > 0.0 else 0.0
	var h := F.cross(p, v)
	var h_squared := F.dot(h, h)
	var h_length := sqrt(h_squared)
	var out := {"altitude_m": r - env.radius_m, "speed_mps": sqrt(vv),
		"vertical_mps": vr, "horizontal_mps": h_length / r if r > 0.0 else 0.0,
		"apoapsis_m": null, "periapsis_m": null, "period_s": null, "eccentricity": null,
		"inclination_deg": null, "specific_energy": 0.5 * vv}
	if mu == 0.0 or r == 0.0:
		return out
	var eccentricity := F.norm(F.add(F.scale(F.cross(v, h), 1.0 / mu), p, -1.0 / r))
	var energy: float = 0.5 * vv - mu / r
	out.eccentricity = eccentricity
	out.specific_energy = energy
	var semilatus := h_squared / mu
	out.periapsis_m = semilatus / (1.0 + eccentricity) - env.radius_m
	if h_length > 0.0:
		# Launch down the -Z runway at +Y gives angular momentum along -X.
		out.inclination_deg = rad_to_deg(acos(clampf(-h[0] / h_length, -1.0, 1.0)))
	if energy < 0.0:
		var a := -mu / (2.0 * energy)
		out.apoapsis_m = a * (1.0 + eccentricity) - env.radius_m
		out.period_s = TAU * sqrt(a * a * a / mu)
	return out


# Lagrange f and g propagation. The eccentric anomaly increment satisfies
# x + b(1−cos x) − c sin x = n Δt. The residual is monotone on a bound
# ellipse. Bracketing keeps Newton's method safe near periapsis.
static func ellipse(p: Array, v: Array, mu: float, dt: float) -> Array:
	var r0 := F.norm(p)
	var a := 1.0 / (2.0 / r0 - F.dot(v, v) / mu)
	var n := sqrt(mu / (a * a * a))
	var m := fmod(n * dt, TAU)
	var b := F.dot(p, v) / sqrt(mu * a)
	var c := 1.0 - r0 / a
	var low := 0.0
	var high := TAU
	var x := m
	while true:
		var error := x + b * (1.0 - cos(x)) - c * sin(x) - m
		if absf(error) < 1e-14:
			break
		if error > 0.0:
			high = x
		else:
			low = x
		var candidate := x - error / (1.0 + b * sin(x) - c * cos(x))
		if candidate <= low or candidate >= high:
			candidate = 0.5 * (low + high)
		if candidate == x:
			break
		x = candidate
	var f := 1.0 - a / r0 * (1.0 - cos(x))
	var g := (m - x + sin(x)) / n
	var p1 := F.add(F.scale(p, f), v, g)
	var r1 := F.norm(p1)
	var df := -sqrt(mu * a) / (r0 * r1) * sin(x)
	var dg := 1.0 - a / r1 * (1.0 - cos(x))
	return [p1, F.add(F.scale(p, df), v, dg)]


# Kick–drift–kick central gravity. External force and changing mass are
# evaluated at the step midpoint. Fuel departs with its local co-rotation.
static func translate(s: Dictionary, delta_v: Array, delta_com: Array, dt: float) -> void:
	var p: Array = s.position_m
	var mu: float = s.environment.mu
	var v := F.add(s.velocity_mps, gravity(p, mu), 0.5 * dt)
	var p1 := F.add(F.add(p, F.add(v, delta_v, 0.5), dt), delta_com)
	s.position_m = p1
	s.velocity_mps = F.add(F.add(v, delta_v), gravity(p1, mu), 0.5 * dt)


# Lift the existing universal-anomaly propagator into the instantaneous
# orbital plane. It also computes the safe integer span before atmospheric
# entry, including near-parabolic and exactly radial trajectories.
static func arc(p: Array, v: Array, env: Dictionary, hz: int, ticks: int, reach := 0.0) -> Array:
	if env.mu == 0.0 or ticks <= 0:
		return []
	var c := elements(p, v, env)
	var limit := boundary(env, reach)
	if c.altitude_m < limit:
		return []
	if c.period_s != null and c.eccentricity < Escape.HIGH_E and c.periapsis_m >= limit:
		var result := ellipse(p, v, env.mu, ticks / float(hz))
		return [ticks, result[0], result[1]]
	var r := F.norm(p)
	var er := F.scale(p, 1.0 / r)
	var h := F.cross(p, v)
	var hmag := F.norm(h)
	var et := F.scale(F.cross(h, er), 1.0 / hmag) if hmag > 0 else F.ZERO
	var alpha: float = 2.0 / r - F.dot(v, v) / env.mu
	if absf(alpha) * r <= 8.0 * Escape.EPS:
		alpha = 0.0
	var elements_2d := {"e": 1.0 if alpha == 0.0 else c.eccentricity, "alpha": alpha,
		"apo": c.apoapsis_m if c.apoapsis_m != null else 0.0}
	var polar := {"altitude_m": c.altitude_m, "vertical_mps": c.vertical_mps,
		"horizontal_mps": hmag / r, "angle_rad": 0.0, "max_altitude_m": c.altitude_m}
	var span := Escape.advance(polar, elements_2d, ticks, env.mu,
		env.radius_m, limit, hz)
	if span <= 0:
		return []
	var radial := F.add(F.scale(er, cos(polar.angle_rad)), et, sin(polar.angle_rad))
	var tangent := F.add(F.scale(et, cos(polar.angle_rad)), er, -sin(polar.angle_rad))
	return [span, F.scale(radial, env.radius_m + polar.altitude_m),
		F.add(F.scale(radial, polar.vertical_mps), tangent, polar.horizontal_mps)]
