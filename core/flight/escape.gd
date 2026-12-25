extends RefCounted
## High-eccentricity and radial vacuum arcs. The universal anomaly x measures
## motion from periapsis, with dimensions sqrt(m). Scalar doubles preserve the
## angular momentum of a small transverse velocity at interplanetary range.
const EPS := 2.220446049250313e-16
const HIGH_E := 1.0 - 0.0001220703125 # 1 - fourth root of binary64 epsilon


# Stumpff integrals U1, U2 and U3. For alpha=0 these are x, x²/2 and x³/6.
# The half-angle identity avoids subtraction near periapsis. The series
# resolves x - U1 near the parabolic limit where the two round to equality.
static func _u1(x: float, alpha: float, beta: float) -> float:
	if alpha == 0.0:
		return x
	return (sin(beta * x) if alpha > 0 else sinh(beta * x)) / beta


static func _u2(x: float, alpha: float, beta: float) -> float:
	var half := _u1(0.5 * x, alpha, beta)
	return 2.0 * half * half


static func _u3(x: float, alpha: float, beta: float) -> float:
	var z := alpha * x * x
	if absf(z) > 1.0:
		return (x - _u1(x, alpha, beta)) / alpha
	var term := 1.0 / 6.0
	var sum := term
	# For |z| <= 1 the next omitted term after this loop is <= 1/23!.
	for k in range(1, 10):
		term *= -z / ((2 * k + 2) * (2 * k + 3))
		if sum + term == sum:
			break
		sum += term
	return x * x * x * sum


# Solve sqrt(mu) * t = peri * x + e * U3(x). Its derivative is the radius.
# The upper bracket follows from the linear and cubic terms. For elliptic
# motion z - sin(z) >= z³/π² on the represented half orbit.
static func _solve(t: float, peri: float, e: float, alpha: float, beta: float) -> float:
	if t == 0.0:
		return 0.0
	var y := absf(t)
	var hi := pow(y * (PI * PI if alpha > 0 else 6.0) / e, 1.0 / 3.0)
	if peri > 0.0:
		hi = minf(hi, y / peri)
	if alpha > 0:
		hi = minf(hi, PI / beta)
	elif alpha < 0:
		# sinh(z) - z grows exponentially. Avoid evaluating hyperbolic
		# functions at the much looser cubic bound on a long escape.
		hi = minf(hi, (asinh(y * beta * beta * beta / e) + 1.5) / beta)
	hi *= 1.0 + 32.0 * EPS
	var lo := 0.0
	for _iteration in 64:
		var mid := 0.5 * (hi + lo)
		if mid == lo or mid == hi:
			break
		var trial := peri * mid + e * _u3(mid, alpha, beta)
		if trial == y:
			return signf(t) * mid
		if trial > y:
			hi = mid
		else:
			lo = mid
	return signf(t) * (lo + hi) * 0.5


static func _time(x: float, peri: float, e: float, alpha: float, beta: float) -> float:
	return peri * x + e * _u3(x, alpha, beta)


# Invert r = peri + e * U2 to find the inbound atmospheric boundary.
static func _entry(radius: float, peri: float, e: float, alpha: float, beta: float) -> float:
	var half := sqrt((radius - peri) / (2.0 * e))
	if alpha > 0.0:
		half = asin(clampf(half * beta, 0.0, 1.0)) / beta
	elif alpha < 0.0:
		half = asinh(half * beta) / beta
	return _time(2.0 * half, peri, e, alpha, beta)


static func advance(s: Dictionary, elements: Dictionary, ticks: int, mu: float,
		surface: float, air: float, hz: int) -> int:
	var r: float = surface + s.altitude_m
	var e: float = elements.e
	var h: float = r * s.horizontal_mps
	var root := sqrt(mu)
	var alpha: float = elements.alpha
	var beta := sqrt(absf(alpha))
	var peri := h * h / (mu * (1.0 + e))
	var u1: float = r * s.vertical_mps / (root * e)
	var x0 := u1
	if alpha < 0.0:
		x0 = asinh(beta * u1) / beta
	elif alpha > 0.0:
		x0 = atan2(beta * u1, 1.0 - alpha * (r - peri) / e) / beta
	var start := _time(x0, peri, e, alpha, beta)
	var period := TAU / (alpha * beta) if alpha > 0 else INF
	var limit := surface + air
	if peri < limit and (s.vertical_mps < 0 or alpha > 0):
		var contact := -_entry(limit, peri, e, alpha, beta)
		if start >= 0.0:
			contact += period
		var available := (contact - start) / root * hz
		if available < 2.0:
			return 0
		if available < float(ticks) + 2.0:
			ticks = mini(ticks, floori(available) - 1)
	if ticks <= 0:
		return 0
	var target := start + float(ticks) / hz * root
	var turns := 0.0
	if alpha > 0.0:
		turns = floorf(target / period + 0.5)
		target -= period * turns
	var x := _solve(target, peri, e, alpha, beta)
	var y := _u1(x, alpha, beta)
	var z := _u2(x, alpha, beta)
	var next := peri + e * z
	if next < limit or not is_finite(next):
		return 0
	var radial := root * e * y / next
	var east := h / next
	var change := 0.0
	if h != 0.0:
		var before := atan2(absf(h) * s.vertical_mps / mu, h * s.horizontal_mps / mu - 1.0)
		var after := atan2(absf(h) * y / root, peri - z)
		change = signf(h) * (after - before + turns * TAU)
	if not is_finite(radial + east + change):
		return 0
	s.angle_rad += change
	s.vertical_mps = radial
	s.horizontal_mps = east
	s.altitude_m = next - surface
	var highest: float = elements.apo if turns > 0.0 else s.altitude_m
	s.max_altitude_m = maxf(s.max_altitude_m, maxf(highest, s.altitude_m))
	return ticks
