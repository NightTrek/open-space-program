extends RefCounted
## Planar, non-rotating axes. Keep all coordinates as 64-bit scalars, even for
## the map. A Vector2 may lose a whole parking orbit at interplanetary scales.

const Vehicle = preload("res://core/flight/vehicle.gd")
const BODIES := {
	"star": {"mu": 1.6e18, "radius_m": 2.4e8, "orbit_m": 0.0, "phase": 0.0, "parent": ""},
	"vela": {"mu": Vehicle.MU, "radius_m": Vehicle.RADIUS, "orbit_m": 2.0e10, "phase": 0.0, "parent": "star"},
	"skein": {"mu": 1.35e11, "radius_m": 300000.0, "orbit_m": 6800000.0, "phase": 1.5, "parent": "vela"},
	"orra": {"mu": 7.0e11, "radius_m": 650000.0, "orbit_m": 2.5e10, "phase": 0.76, "parent": "star"},
}
const PARKING_M := {"skein": 330000.0, "orra": 750000.0}


# Reconstructing an epoch from independently serialized earlier timestamps
# may round its last bit differently. Resolve one binary64 rounding interval
# as a single event so completion and the associated impulse stay atomic.
static func reached(epoch: float, boundary: float) -> bool:
	return epoch >= boundary or boundary - epoch <= absf(boundary) * 2.220446049250313e-16


static func mean_motion(mu: float, radius: float) -> float:
	return sqrt(mu / radius) / radius


static func rate(body: String) -> float:
	var b: Dictionary = BODIES[body]
	return mean_motion(BODIES[b.parent].mu, b.orbit_m) if b.parent else 0.0


static func longitude(body: String, epoch_s: float) -> float:
	return fposmod(BODIES[body].phase + rate(body) * epoch_s, TAU)


static func sphere(body: String) -> float:
	var b: Dictionary = BODIES[body]
	return b.orbit_m * pow(b.mu / BODIES[b.parent].mu, 0.4)


static func orbit(body: String, radius: float, angle: float, epoch: float) -> Dictionary:
	return {"primary": body, "radius_m": radius, "angle_rad": angle, "epoch_s": epoch}


static func polar(radius: float, angle: float, up: float, east: float) -> Dictionary:
	var c := cos(angle)
	var s := sin(angle)
	return {"x_m": radius * c, "y_m": radius * s, "vx_mps": up * c - east * s, "vy_mps": up * s + east * c,
		"angle_rad": fposmod(angle, TAU), "radius_m": radius, "vertical_mps": up, "horizontal_mps": east,
		"speed_mps": sqrt(up * up + east * east)}


static func circular(park: Dictionary, epoch: float) -> Dictionary:
	var radius: float = park.radius_m
	var n := mean_motion(BODIES[park.primary].mu, radius)
	return polar(radius, park.angle_rad + n * (epoch - park.epoch_s), 0.0, n * radius)


static func _add(p: Dictionary, q: Dictionary, sign_value: float) -> void:
	p.x_m += sign_value * q.x_m
	p.y_m += sign_value * q.y_m
	p.vx_mps += sign_value * q.vx_mps
	p.vy_mps += sign_value * q.vy_mps


# Cancel common ancestors before summing coordinates. A landing point on
# Skein does not need to be obtained by subtracting two heliocentric vectors.
static func ephemeris(body: String, epoch: float, frame := "star") -> Dictionary:
	if not BODIES.has(body) or not BODIES.has(frame) or not is_finite(epoch):
		return {}
	var out := {"body": body, "frame": frame, "epoch_s": epoch, "x_m": 0.0, "y_m": 0.0,
		"vx_mps": 0.0, "vy_mps": 0.0}
	var terms := {}
	for which in [body, frame]:
		var sign_value := 1.0 if which == body else -1.0
		if body == frame:
			break
		var b: String = which
		while b != "star":
			terms[b] = terms.get(b, 0.0) + sign_value
			b = BODIES[b].parent
	for key in terms:
		if terms[key] != 0.0:
			var r: float = BODIES[key].orbit_m
			_add(out, polar(r, longitude(key, epoch), 0.0, rate(key) * r), terms[key])
	out.angle_rad = atan2(out.y_m, out.x_m)
	out.radius_m = sqrt(out.x_m * out.x_m + out.y_m * out.y_m)
	out.altitude_m = out.radius_m - BODIES[frame].radius_m
	out.speed_mps = sqrt(out.vx_mps * out.vx_mps + out.vy_mps * out.vy_mps)
	return out


static func project(p: Dictionary, primary: String, epoch: float, frame: String) -> Dictionary:
	if not BODIES.has(frame):
		return {}
	if primary != frame:
		_add(p, ephemeris(primary, epoch, frame), 1.0)
	p.body = primary
	p.frame = frame
	p.epoch_s = epoch
	p.altitude_m = p.radius_m - BODIES[primary].radius_m
	return p


# Conic segment measured from periapsis. The ellipse's eccentric anomaly
# increases from 0 to π on an outbound leg, π to 2π on an inbound leg.
static func ellipse(primary: String, kind: String, start: float, end: float,
		peri: float, apo: float, argument: float, inbound := false) -> Dictionary:
	return {"kind": kind, "shape": "ellipse", "primary": primary, "start_s": start,
		"end_s": end, "a_m": 0.5 * (peri + apo), "e": (apo - peri) / (apo + peri),
		"argument_rad": argument, "mean0_rad": PI if inbound else 0.0}


static func coast(park: Dictionary, start: float, end: float) -> Dictionary:
	return ellipse(park.primary, "wait", start, end, park.radius_m, park.radius_m, park.angle_rad)


# Strictly monotone Kepler equations. Bisect until either the result is
# representable or both ends are adjacent floating point numbers.
static func anomaly(mean: float, e: float) -> float:
	if mean == 0.0 or e == 0.0:
		return mean
	var lo := 0.0
	var hi := absf(mean) + e
	if e > 1:
		hi = asinh(absf(mean) / e) + 1.0
		while e * sinh(hi) - hi < absf(mean):
			hi *= 2.0
	while true:
		var mid := 0.5 * (lo + hi)
		if mid == lo or mid == hi:
			return signf(mean) * mid
		var value := e * sinh(mid) - mid if e > 1 else mid - e * sin(mid)
		if value == absf(mean):
			return signf(mean) * mid
		if value > absf(mean):
			hi = mid
		else:
			lo = mid
	return 0.0


static func conic(leg: Dictionary, epoch: float) -> Dictionary:
	var a: float = leg.a_m
	var e: float = leg.e
	var mu: float = BODIES[leg.primary].mu
	var mean: float = leg.mean0_rad + mean_motion(mu, a) * (epoch - leg.start_s)
	if e < 1:
		mean = fposmod(mean + PI, TAU) - PI
	var z := anomaly(mean, e)
	var x := cosh(z) if e > 1 else cos(z)
	var y := sinh(z) if e > 1 else sin(z)
	var r := a * absf(1.0 - e * x)
	var root := sqrt(absf(1.0 - e * e))
	var angle := atan2(root * y, e - x if e > 1 else x - e)
	var scale := sqrt(mu * a) / r
	return polar(r, leg.argument_rad + angle, scale * e * y, scale * root)


# A powered segment follows a radial cubic and a linear angular-rate ramp.
# The required inertial thrust includes gravity, centrifugal and Coriolis terms.
static func powered(leg: Dictionary, fraction: float) -> Dictionary:
	var t := fraction
	var duration: float = leg.end_s - leg.start_s
	var r: float = leg.r0_m + t * (leg.c1 + t * (leg.c2 + t * leg.c3))
	var dr: float = (leg.c1 + t * (2 * leg.c2 + t * 3 * leg.c3)) / duration
	var ddr: float = (2 * leg.c2 + 6 * leg.c3 * t) / (duration * duration)
	var omega: float = leg.omega0 + t * leg.d_omega
	var theta: float = leg.angle0 + t * duration * (leg.omega0 + 0.5 * t * leg.d_omega)
	var a_r: float = ddr - r * omega * omega + BODIES.skein.mu / (r * r)
	var a_e: float = r * leg.d_omega / duration + 2.0 * dr * omega
	var out := polar(r, theta, dr, r * omega)
	out.thrust_mps2 = sqrt(a_r * a_r + a_e * a_e)
	return out


static func on_leg(leg: Dictionary, epoch: float, frame: String) -> Dictionary:
	var p: Dictionary
	if leg.shape == "powered":
		p = powered(leg, (epoch - leg.start_s) / (leg.end_s - leg.start_s))
	else:
		p = conic(leg, epoch)
	p.leg = leg.kind
	return project(p, leg.primary, epoch, frame)


static func parked(park: Dictionary, epoch: float, frame: String) -> Dictionary:
	if park.is_empty() or not is_finite(epoch):
		return {}
	var p := circular(park, epoch)
	p.leg = "parking"
	return project(p, park.primary, epoch, frame)


static func sample(plan: Dictionary, epoch: float, frame := "star") -> Dictionary:
	if not plan.has("segments") or not is_finite(epoch) or not BODIES.has(frame):
		return {}
	if epoch < plan.start_s:
		return parked(plan.start_orbit, epoch, frame)
	for segment in plan.segments:
		if not reached(epoch, segment.end_s):
			return on_leg(segment, epoch, frame)
	if plan.get("destination") == "surface":
		var leg: Dictionary = plan.segments.back()
		var p := powered(leg, 1.0)
		p.leg = "surface"
		return project(p, "skein", epoch, frame)
	return parked(plan.end_orbit, epoch, frame)
