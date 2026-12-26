extends RefCounted
## Pure two-point shooting. All inputs are SI triples in one inertial
## frame. The destination state is evaluated at the requested ingress.
const Lambert = preload("res://core/maneuvers/lambert.gd")
const F = Lambert.F
const G = Lambert.G
const EPS := 2.220446049250313e-16
const NORTH := [-1.0, 0.0, 0.0]

enum Status { CONVERGED, NO_ARC, NO_OFFSET, ITERATIONS, INTERRUPTED }


class Shot:
	var status := Status.ITERATIONS
	var iterations := 0
	var residual_m := INF
	var launch := []
	var arrival := []
	var point := []


# The component of the requested orbital pole perpendicular to the
# incoming velocity determines the side of the aim point. At a pole the
# entire circle is equivalent. Select the least aligned coordinate axis
# from the fixed pole so tiny perturbations of velocity keep the same side.
static func _reference(speed: Array, pole: Array, drift_mps := 0.0) -> Array:
	var axis := F.cross(speed, pole)
	var resolution := maxf(EPS * F.dot(speed, speed), drift_mps * drift_mps)
	if F.dot(axis, axis) > resolution * F.dot(pole, pole):
		return pole
	var pick := 0
	for i in [1, 2]:
		if absf(pole[i]) < absf(pole[pick]):
			pick = i
	var fallback := [0.0, 0.0, 0.0]
	fallback[pick] = 1.0
	return fallback


## Conservation of energy gives v_p² at periapsis. Conservation of
## angular momentum gives the perpendicular offset b = r_p v_p / v.
static func offset(speed: Array, sphere_m: float, periapsis_m: float, mu: float,
		pole: Array = NORTH) -> Array:
	if not F.valid(speed) or not F.valid(pole) or not is_finite(sphere_m + periapsis_m + mu) \
			or mu <= 0.0 or periapsis_m <= 0.0 or periapsis_m >= sphere_m or F.norm(pole) == 0.0:
		return []
	var vv := F.dot(speed, speed)
	if vv <= 0.0 or not is_finite(vv):
		return []
	var b2 := periapsis_m ** 2 + 2.0 * mu * periapsis_m * (1.0 - periapsis_m / sphere_m) / vv
	if b2 >= sphere_m ** 2:
		return []
	var side := G.unit(F.cross(speed, _reference(speed, pole)))
	var along := -sqrt((sphere_m ** 2 - b2) / vv)
	return F.add(F.scale(speed, along), side, sqrt(b2))


static func solve(start: Dictionary, destination: Dictionary, seconds: float, parent_mu: float,
		sphere_m: float, periapsis_m: float, mu: float, pole: Array, iterations: int,
		tolerance_m: float, stop := Callable()) -> Shot:
	var shot := Shot.new()
	var center: Array = destination.position_m
	var point := F.ZERO.duplicate()
	var reference := pole
	var prior := []
	var step := []
	for i in iterations:
		if stop.is_valid() and stop.call():
			shot.status = Status.INTERRUPTED
			return shot
		shot.iterations += 1
		var ellipse := Lambert.solve(start.position_m, start.velocity_mps,
			F.add(center, point), seconds, parent_mu)
		if not ellipse or not F.valid(ellipse.launch) or not F.valid(ellipse.arrival):
			shot.status = Status.NO_ARC
			return shot
		var inbound := F.add(ellipse.arrival, destination.velocity_mps, -1.0)
		# A centre-targeted seed is uncertain by an offset on the scale
		# of the sphere. If the transverse motion covers less than one
		# sphere, the incoming pole is a poor guide to a stable side.
		reference = _reference(inbound, reference, sphere_m / seconds if i == 0 else 0.0)
		var aim := offset(inbound, sphere_m, periapsis_m, mu, reference)
		if not aim:
			shot.status = Status.NO_OFFSET
			return shot
		var residual := F.add(aim, point, -1.0)
		shot.residual_m = F.norm(residual)
		if i > 0 and shot.residual_m <= tolerance_m:
			shot.status = Status.CONVERGED
			shot.launch = ellipse.launch
			shot.arrival = ellipse.arrival
			shot.point = aim
			return shot
		# Oscillation indicates an overstep. Estimate the inverse slope
		# along the last displacement by least squares and shorten only
		# when the resulting scalar secant step lies inside this step.
		var fraction := 1.0
		if prior and F.dot(prior, residual) < 0.0:
			var change := F.add(residual, prior, -1.0)
			var secant := -F.dot(step, change) / F.dot(change, change)
			if secant > 0.0 and secant < 1.0:
				fraction = secant
		step = F.scale(residual, fraction)
		point = aim if fraction == 1.0 else F.add(point, step)
		prior = residual
	return shot
