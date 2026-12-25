extends RefCounted
## A Hohmann half ellipse between finite influence spheres. At each sphere
## choose a patch angle yielding the requested periapsis and forward angular
## momentum in the child frame. The parent and child arcs share x, y, vx, vy.

const Paths = preload("res://core/routes/paths.gd")
const Stages = preload("res://core/routes/stages.gd")


static func error(text: String) -> Dictionary:
	return {"ok": false, "reason": text}


static func _endpoint(park: Dictionary, parent: String, sign_value: float) -> Dictionary:
	var body: String = park.primary
	var b: Dictionary = Paths.BODIES[body]
	var direct := body == parent
	var radius: float = park.radius_m if direct else b.orbit_m
	return {"direct": direct, "orbit_m": radius, "radius_m": park.radius_m,
		"primary": body, "side": sign_value, "mu": b.mu, "psi": 0.0,
		"boundary_m": 0.0 if direct else Paths.sphere(body), "dt": 0.0, "offset": 0.0}


static func _intersect(q: Dictionary, speed: float, mu: float) -> bool:
	var circular := sqrt(q.mu / q.radius_m)
	q.dv = absf(speed - circular)
	q.next = 0.0
	if q.direct:
		return true
	# Relative velocity in the child's outward and east directions at the patch.
	var east := speed * cos(q.offset) - sqrt(mu / q.orbit_m)
	var up := -speed * sin(q.offset)
	var patch_speed2 := up * up + east * east
	var peri_speed := sqrt(patch_speed2 + 2.0 * q.mu * (1.0 / q.radius_m - 1.0 / q.boundary_m))
	var tangent: float = peri_speed * q.radius_m / q.boundary_m
	if tangent * tangent >= patch_speed2:
		return false
	var radial: float = q.side * sqrt(patch_speed2 - tangent * tangent)
	q.next = atan2(east, up) - atan2(tangent, radial)
	q.dv = absf(peri_speed - circular)
	q.e = peri_speed * peri_speed * q.radius_m / q.mu - 1.0
	if q.e <= 0.0 or q.e == 1.0:
		return false
	q.a_m = q.radius_m / absf(q.e - 1.0)
	q.f = acos(clampf((q.radius_m * (1.0 + q.e) / q.boundary_m - 1.0) / q.e, -1.0, 1.0))
	if q.e > 1:
		var h := acosh((q.boundary_m / q.a_m + 1.0) / q.e)
		q.mean = q.e * sinh(h) - h
	else:
		var z := acos(clampf((1.0 - q.boundary_m / q.a_m) / q.e, -1.0, 1.0))
		q.mean = z - q.e * sin(z)
	q.dt = q.mean / Paths.mean_motion(q.mu, q.a_m)
	return is_finite(q.dt)


static func _solve(source: Dictionary, target: Dictionary, mu: float) -> float:
	var endpoints := [source, target]
	# Double-precision fixed point iteration on two angular unknowns. Refuse a
	# non-converging branch instead of bridging it with a fictitious impulse.
	for _iteration in 64:
		for q in endpoints:
			var x: float = q.orbit_m + q.boundary_m * cos(q.psi)
			var y: float = q.boundary_m * sin(q.psi)
			q.r = sqrt(x * x + y * y)
			q.offset = atan2(y, x)
		var a: float = 0.5 * (source.r + target.r)
		var change := 0.0
		for q in endpoints:
			var speed := sqrt(mu * (2.0 / q.r - 1.0 / a))
			if not _intersect(q, speed, mu):
				return -1.0
			change = maxf(change, absf(q.next - q.psi))
		if change <= 1e-14:
			return PI / Paths.mean_motion(mu, a)
		for q in endpoints:
			q.psi = q.next
	return -1.0


static func _patch(q: Dictionary, epoch: float, angle: float) -> Dictionary:
	var departure: bool = q.side > 0
	return {"kind": "escape" if departure else "approach", "primary": q.primary,
		"start_s": epoch if departure else epoch - q.dt, "end_s": epoch + q.dt if departure else epoch,
		"a_m": q.a_m, "e": q.e, "argument_rad": angle, "mean0_rad": 0.0 if departure else -q.mean,
		"shape": "hyperbola" if q.e > 1.0 else "ellipse"}


static func _wait(angle: float, relative_rate: float) -> float:
	return fposmod(angle * signf(relative_rate), TAU) / absf(relative_rate)


static func _burn(plan: Dictionary, at: float, kind: String, cost: float) -> void:
	if cost > 0.0:
		plan.burns.append({"at_s": at, "kind": kind, "dv_mps": cost})


# For a planet-to-planet alignment the parking orbit must also meet the
# outgoing hyperbola's periapsis. Lengthen one or more complete revolutions
# by a small amount, then coast the remaining angle on the parking circle.
static func _planet_wait(plan: Dictionary, source: Dictionary, target: Dictionary,
		central: float, n: float) -> float:
	var t: float = plan.start_s
	var park: Dictionary = plan.start_orbit
	var rate := Paths.rate(target.primary) - Paths.rate(source.primary)
	var alpha: float = Paths.longitude(source.primary, t + source.dt) + source.offset
	var beta: float = Paths.longitude(target.primary, t + source.dt + central) + target.offset
	var wait := _wait(PI + alpha - beta, rate)
	var synodic := TAU / absf(rate)
	var period := TAU / n
	plan.window_period_s = synodic
	wait += synodic * plan.skip_windows
	var phase_time := 0.0
	var loops := 0
	var axis := 0.0
	while true:
		if not is_finite(wait) or wait > 9223372036854775808.0 / Paths.Vehicle.HZ:
			return -1.0
		var theta: float = Paths.longitude(source.primary, t + wait + source.dt) + source.psi - source.f
		var last_arc := fposmod(theta - park.angle_rad, TAU) / n
		phase_time = wait - last_arc
		if absf(phase_time) < 1e-8:
			phase_time = 0.0
			break
		loops = floori(phase_time / period)
		if loops >= 1:
			axis = park.radius_m * pow(phase_time / (loops * period), 2.0 / 3.0)
			if 2.0 * axis - park.radius_m < source.boundary_m:
				break
		# Jump directly to a window where even the longest phase delay
		# would fit inside the influence sphere.
		var max_ratio := pow((1.0 + source.boundary_m / park.radius_m) * 0.5, 1.5)
		if max_ratio <= 1.0:
			return -1.0
		var feasible := period * (2.0 + ceilf(1.0 / (max_ratio - 1.0)))
		wait += synodic * maxf(1.0, ceilf((feasible - wait) / synodic))
	if phase_time > 0.0:
		var dv: float = sqrt(source.mu * (2.0 / park.radius_m - 1.0 / axis)) - n * park.radius_m
		_burn(plan, t, "phase", absf(dv))
		_burn(plan, t + phase_time, "phase_end", absf(dv))
		plan.phase_mps = absf(dv) * 2.0
		plan.segments.append(Paths.ellipse(park.primary, "phasing", t, t + phase_time,
			park.radius_m, 2.0 * axis - park.radius_m, park.angle_rad))
	if wait > phase_time:
		plan.segments.append(Paths.coast(park, t + phase_time, t + wait))
	return wait


static func make(physical: Dictionary, park: Dictionary, destination: String,
		home_radius: float, trim: float, skip_windows := 0) -> Dictionary:
	if skip_windows < 0:
		return error("Choose a nonnegative number of future windows.")
	var origin: String = park.primary
	if not ((origin == "vela" and destination in ["skein", "orra"]) or (destination == "vela" and origin in ["skein", "orra"])):
		return error("Choose a route between Vela and either Skein or Orra.")
	var parent := "vela" if "skein" in [origin, destination] else "star"
	var end_radius: float = home_radius if destination == "vela" else Paths.PARKING_M[destination]
	var source := _endpoint(park, parent, 1.0)
	var target := _endpoint(Paths.orbit(destination, end_radius, 0.0, 0.0), parent, -1.0)
	for q in [source, target]:
		if not q.direct and q.radius_m >= q.boundary_m:
			return error("Choose a parking orbit inside this body's influence sphere.")
		if q.direct and q.radius_m >= Paths.BODIES.skein.orbit_m - Paths.sphere("skein"):
			return error("The inner Vela orbit intersects the Skein encounter region.")
	var central := _solve(source, target, Paths.BODIES[parent].mu)
	if central <= 0.0:
		return error("No continuous forward transfer found from these parking radii.")
	var start: float = park.epoch_s
	var plan := {"ok": true, "reason": "", "origin": origin, "destination": destination, "parent": parent,
		"start_s": start, "start_orbit": park, "segments": [], "burns": [], "skip_windows": skip_windows,
		"trim_mps": trim, "phase_mps": 0.0, "depart_mps": source.dv, "capture_mps": target.dv}
	_burn(plan, start, "circularize", trim)
	var n := Paths.mean_motion(source.mu, park.radius_m)
	var wait := 0.0
	if parent == "star":
		wait = _planet_wait(plan, source, target, central, n)
		if wait < 0:
			return error("The next joint alignment is outside clock precision.")
	else:
		var need: float
		if source.direct:
			need = Paths.longitude(destination, start + central) + target.offset - PI
		else:
			need = Paths.longitude(origin, start + source.dt) + source.psi - source.f
		var rate := n - Paths.rate("skein")
		wait = _wait(need - park.angle_rad, rate)
		plan.window_period_s = TAU / absf(rate)
		wait += plan.window_period_s * skip_windows
		if wait > 0.0:
			plan.segments.append(Paths.coast(park, start, start + wait))
	var departure := start + wait
	var enter: float = departure + source.dt
	var leave := enter + central
	var arrival: float = leave + target.dt
	if not is_finite(arrival) or leave <= enter or arrival <= start or arrival * Paths.Vehicle.HZ >= 9223372036854775808.0:
		return error("The transfer is outside clock precision.")
	var theta: float = park.angle_rad + n * wait
	if not source.direct:
		var child_angle := Paths.longitude(origin, enter)
		var peri: float = child_angle + source.psi - source.f
		plan.segments.append(_patch(source, departure, peri))
		theta = child_angle + source.offset
	var inward: bool = source.r > target.r
	plan.segments.append(Paths.ellipse(parent, "cruise", enter, leave, minf(source.r, target.r),
		maxf(source.r, target.r), theta - (PI if inward else 0.0), inward))
	var arrival_angle := theta + PI
	if not target.direct:
		arrival_angle = Paths.longitude(destination, leave) + target.psi + target.f
		plan.segments.append(_patch(target, arrival, arrival_angle))
	_burn(plan, departure, "depart", source.dv)
	_burn(plan, arrival, "capture", target.dv)
	plan.wait_s = wait
	plan.departure_s = departure
	plan.arrival_s = arrival
	plan.travel_s = arrival - departure
	plan.end_orbit = Paths.orbit(destination, end_radius, arrival_angle, arrival)
	Stages.quote(physical, plan)
	return plan
