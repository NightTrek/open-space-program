extends RefCounted
## Two-body solver shared by the controlled ship and detached hardware
## about each primary. Coordinates are inertial polar, with prograde east.

const Escape = preload("res://core/flight/escape.gd")


# Instantaneous osculating ellipse. For a parabolic or open trajectory
# periapsis still exists, but no finite apoapsis or return period does.
static func elements(state: Dictionary, mu: float, surface: float) -> Dictionary:
	var r: float = surface + state.altitude_m
	var u: float = state.vertical_mps
	var v: float = state.horizontal_mps
	var momentum := r * v
	var reciprocal := 2.0 / r - (u * u + v * v) / mu
	# A speed computed from sqrt(2 mu/r) can straddle the zero-energy
	# boundary by a few binary64 ulps after squaring.
	if absf(reciprocal) * r <= 8.0 * Escape.EPS:
		reciprocal = 0.0
	var eccentricity := sqrt(pow(momentum * v / mu - 1.0, 2) + pow(momentum * u / mu, 2))
	if reciprocal == 0.0:
		eccentricity = 1.0
	return {
		"a": 1.0 / reciprocal if reciprocal > 0 else 0.0, "e": eccentricity, "alpha": reciprocal,
		"peri": momentum * momentum / (mu * (1.0 + eccentricity)) - surface,
		"apo": (1.0 + eccentricity) / reciprocal - surface if reciprocal > 0 else 0.0,
	}


# Advance a vacuum coast up to one tick before atmospheric entry. Use
# universal variables where the usual ellipse loses precision or is open.
static func coast(state: Dictionary, ticks: int, mu: float, surface: float, boundary: float, hz: int) -> int:
	var dt := 1.0 / hz
	var orbit := elements(state, mu, surface)
	var a: float = orbit.a
	var e: float = orbit.e
	if a <= 0 or e >= Escape.HIGH_E:
		return Escape.advance(state, orbit, ticks, mu, surface, boundary, hz)
	var r: float = surface + state.altitude_m
	var momentum: float = r * state.horizontal_mps
	var n := sqrt(mu / (a * a * a))
	var e0 := atan2(r * state.vertical_mps / sqrt(mu * a), 1.0 - r / a)
	var m0 := e0 - e * sin(e0)
	if orbit.peri < boundary and e > 0:
		if state.altitude_m <= boundary and state.vertical_mps <= 0:
			return 0
		var entry := TAU - acos(clampf((1.0 - (surface + boundary) / a) / e, -1.0, 1.0))
		var until := fposmod(entry - e * sin(entry) - m0, TAU) / n
		ticks = mini(ticks, floori(until * hz) - 1)
		if ticks <= 0 or until < 2 * dt:
			return 0
	var mean := m0 + ticks * dt * n
	var lo := mean - e
	var hi := mean + e
	for i in 55:
		var trial := (lo + hi) * 0.5
		if trial - e * sin(trial) < mean:
			lo = trial
		else:
			hi = trial
	var e1 := (lo + hi) * 0.5
	var beta := e / (1.0 + sqrt(1.0 - e * e))
	var turn := e1 - e0 + 2.0 * (atan2(beta * sin(e1), 1 - beta * cos(e1))
		- atan2(beta * sin(e0), 1 - beta * cos(e0)))
	var r1 := a * (1.0 - e * cos(e1))
	state.altitude_m = r1 - surface
	state.vertical_mps = sqrt(mu * a) * e * sin(e1) / r1
	state.horizontal_mps = momentum / r1
	state.angle_rad += signf(momentum) * turn
	var highest: float = orbit.apo if e1 - e0 >= fposmod(PI - e0, TAU) else state.altitude_m
	# The conic extremum and endpoint use different operations and can
	# round in opposite directions on a circular orbit.
	state.max_altitude_m = maxf(state.max_altitude_m, maxf(highest, state.altitude_m))
	return ticks
