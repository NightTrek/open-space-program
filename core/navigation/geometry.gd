extends RefCounted

const Vehicle = preload("res://core/flight/vehicle.gd")
const R := Vehicle.RADIUS
const MU := Vehicle.MU


# Components of the chaser minus the target in the target's instantaneous
# radial/tangential basis. The velocity is inertial, without a rotating-frame term.
static func relative(ship, target) -> Dictionary:
	var s: Dictionary = ship.state
	var t: Dictionary = target.state
	var r: float = R + s.altitude_m
	var phi: float = s.angle_rad - t.angle_rad
	var x := r * sin(phi)
	var y: float = r * cos(phi) - (R + t.altitude_m)
	var vx: float = s.vertical_mps * sin(phi) + s.horizontal_mps * cos(phi) - t.horizontal_mps
	var vy: float = s.vertical_mps * cos(phi) - s.horizontal_mps * sin(phi) - t.vertical_mps
	var distance := sqrt(x * x + y * y)
	var dot_rv := x * vx + y * vy
	return {"tangential_m": x, "radial_m": y, "tangential_mps": vx, "radial_mps": vy,
		"distance_m": distance, "relative_mps": sqrt(vx * vx + vy * vy),
		"closing_mps": -dot_rv / distance if distance > 0 else 0.0}


static func phasing(ship, target) -> Dictionary:
	if ship == null or target == null or ship == target:
		return {"ok": false, "reason": "Select two different vessels."}
	var s: Dictionary = ship.state
	var t: Dictionary = target.state
	var r1: float = R + s.altitude_m
	var r2: float = R + t.altitude_m
	var a := (r1 + r2) * 0.5
	var n1 := sqrt(MU / (r1 * r1 * r1))
	var n2 := sqrt(MU / (r2 * r2 * r2))
	var direction := signf(s.horizontal_mps)
	if direction == 0 or direction != signf(t.horizontal_mps):
		return {"ok": false, "reason": "This estimate needs two co-rotating orbits."}
	var duration := PI * sqrt(a * a * a / MU)
	var lead := wrapf(PI - duration * n2, -PI, PI)
	var phase := wrapf(direction * (t.angle_rad - s.angle_rad), -PI, PI)
	var drift := n2 - n1
	var wait := fposmod((lead - phase) * signf(drift), TAU) / absf(drift) if drift != 0 else 0.0
	return {"ok": true, "reason": "", "wait_s": wait, "transfer_s": duration,
		"coorbital": drift == 0.0, "wait_defined": drift != 0.0 or phase == lead,
		"required_deg": rad_to_deg(lead), "phase_deg": rad_to_deg(phase),
		"departure_mps": direction * (sqrt(MU * (2.0 / r1 - 1.0 / a)) - sqrt(MU / r1)),
		"arrival_mps": direction * (sqrt(MU / r2) - sqrt(MU * (2.0 / r2 - 1.0 / a))),
		"n1": n1, "n2": n2, "direction": direction}
