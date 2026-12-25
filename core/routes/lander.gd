extends RefCounted
## Powered radial/azimuthal profiles between low Skein orbit and the surface
## controller. The propulsion rating is the same on both sides of the handoff.

const Paths = preload("res://core/routes/paths.gd")
const EXHAUST_MPS := 3200.0
const THRUST_N := 4500.0
const HANDOFF_M := 90.0
const VERTICAL_MPS := -5.0
# Positive abscissae and weights of the 16-point Gauss-Legendre rule.
const NODES := [
	[0.09501250983763744, 0.1894506104550685], [0.2816035507792589, 0.1826034150449236],
	[0.4580167776572274, 0.1691565193950025], [0.6178762444026437, 0.1495959888165767],
	[0.7554044083550030, 0.1246289712555339], [0.8656312023878318, 0.0951585116824928],
	[0.9445750230732326, 0.0622535239386479], [0.9894009349916499, 0.0271524594117541],
]


static func error(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


static func _powered_dv(leg: Dictionary, fraction: float) -> float:
	var integral := 0.0
	for pair in NODES:
		var low: float = fraction * 0.5 * (1.0 - pair[0])
		var high: float = fraction - low
		var acc: float = Paths.powered(leg, low).thrust_mps2 + Paths.powered(leg, high).thrust_mps2
		integral += pair[1] * acc
	return 0.5 * fraction * integral * (leg.end_s - leg.start_s)


static func fuel_at(plan: Dictionary, epoch: float) -> float:
	var leg: Dictionary = plan.segments[0]
	var fraction := clampf((epoch - leg.start_s) / (leg.end_s - leg.start_s), 0.0, 1.0)
	var dv := _powered_dv(leg, fraction)
	for burn in plan.burns:
		if Paths.reached(epoch, burn.at_s):
			dv += burn.dv_mps
	return maxf(0.0, plan.initial_mass_kg * exp(-dv / EXHAUST_MPS) - plan.dry_kg)


# The carrier kept moving while the lander was below it. An ellipse with
# periapsis at parking height delays the lander until the carrier reaches it.
# Solve for the number of loops from available impulse and the local sphere.
static func _rendezvous(plan: Dictionary, park: Dictionary) -> bool:
	var start: float = plan.arrival_s
	var lander := Paths.powered(plan.segments.front(), 1.0)
	var carrier := Paths.circular(park, start)
	var ahead := fposmod(lander.angle_rad - carrier.angle_rad, TAU)
	if ahead == 0.0:
		return true
	var budget: float = plan.available_mps - plan.total_mps
	if budget <= 0.0:
		return false
	var mu: float = Paths.BODIES.skein.mu
	var r: float = park.radius_m
	var n := Paths.mean_motion(mu, r)
	var speed := n * r
	var sphere_axis := 0.5 * (r + Paths.sphere("skein"))
	var delta := minf(0.5 * budget, sqrt(mu * (2.0 / r - 1.0 / sphere_axis)) - speed)
	var max_ratio := pow(2.0 - (1.0 + delta / speed) ** 2, -1.5)
	if max_ratio <= 1.0:
		return false
	var loops := 1.0 + floorf(ahead / (TAU * (max_ratio - 1.0)))
	var period := (TAU + ahead / loops) / n
	var axis := r * pow(period * n / TAU, 2.0 / 3.0)
	var dv := sqrt(mu * (2.0 / r - 1.0 / axis)) - speed
	var end := start + period * loops
	if not is_finite(end) or not is_finite(axis) or 2.0 * dv > budget:
		return false
	plan.segments.append(Paths.ellipse("skein", "rendezvous", start, end, r, 2.0 * axis - r, lander.angle_rad))
	plan.burns.append({"at_s": start, "kind": "phase", "dv_mps": dv})
	plan.burns.append({"at_s": end, "kind": "match", "dv_mps": dv})
	plan.phase_mps = 2.0 * dv
	plan.total_mps += plan.phase_mps
	plan.arrival_s = end
	plan.loops = loops
	return true


static func plan_leg(park: Dictionary, start: float, descent: bool, lander: Dictionary,
		surface: Dictionary, span: float) -> Dictionary:
	var end := start + span
	if span <= 0.0 or not is_finite(end) or end == start:
		return error("Choose a positive, representable powered flight time.")
	var radial: float = Paths.BODIES.skein.radius_m + surface.altitude_m
	var n := Paths.mean_motion(Paths.BODIES.skein.mu, park.radius_m)
	var r0: float = park.radius_m if descent else radial
	var r1: float = radial if descent else park.radius_m
	var v0: float = 0.0 if descent else surface.vertical_mps
	var v1: float = surface.vertical_mps if descent else 0.0
	var omega0: float = n if descent else surface.horizontal_mps / radial
	var omega1: float = 0.0 if descent else n
	var angle: float = Paths.circular(park, start).angle_rad if descent else surface.angle_rad
	var leg := {"primary": "skein", "kind": "descent" if descent else "ascent", "shape": "powered",
		"start_s": start, "end_s": end, "angle0": angle, "omega0": omega0, "d_omega": omega1 - omega0,
		"r0_m": r0, "c1": span * v0, "c2": 3.0 * (r1 - r0) - span * (2.0 * v0 + v1),
		"c3": 2.0 * (r0 - r1) + span * (v0 + v1)}
	var mass: float = lander.dry_kg + lander.fuel_kg
	var max_thrust := 0.0
	# Sample the extremal load and intermediate loads using the actual
	# decreasing mass. This is a feasibility estimate, not the surface solver.
	for i in 33:
		var fraction := i / 32.0
		var p := Paths.powered(leg, fraction)
		var force: float = p.thrust_mps2 * mass * exp(-_powered_dv(leg, fraction) / EXHAUST_MPS)
		if not is_finite(force) or p.radius_m < Paths.BODIES.skein.radius_m:
			return error("Powered flight path intersects the surface or is not finite.")
		max_thrust = maxf(max_thrust, force)
	if max_thrust > THRUST_N:
		return error("Profile needs %.1f N. Adjust powered duration or reduce lander mass." % max_thrust)
	var cost := _powered_dv(leg, 1.0)
	var budget := EXHAUST_MPS * log(mass / lander.dry_kg)
	if cost > budget:
		return error("Lander short by %.1f m/s for powered flight." % (cost - budget))
	var plan := {"ok": true, "reason": "", "origin": "skein" if descent else "surface",
		"destination": "surface" if descent else "skein", "start_orbit": park, "end_orbit": park,
		"start_s": start, "departure_s": start, "arrival_s": end, "wait_s": 0.0, "segments": [leg],
		"burns": [], "available_mps": budget, "total_mps": cost, "phase_mps": 0.0,
		"max_thrust_n": max_thrust, "initial_mass_kg": mass, "dry_kg": lander.dry_kg,
		"depart_mps": cost, "capture_mps": 0.0, "burn_s": span}
	if not descent and not _rendezvous(plan, park):
		return error("Insufficient lander impulse to match the moving carrier.")
	plan.travel_s = plan.arrival_s - start
	plan.margin_mps = budget - plan.total_mps
	plan.remaining_kg = fuel_at(plan, plan.arrival_s)
	plan.fuel_kg = lander.fuel_kg - plan.remaining_kg
	return plan
