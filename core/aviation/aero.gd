extends RefCounted
## Forces and moments for two semi-wings, a tailplane, a fin and the hull.
## Every panel sees its local air velocity, including body rotation.
const Axes = preload("res://core/aviation/axes.gd")
const Flight = preload("res://core/flight/vehicle.gd")
const STALL := 15.0 * PI / 180.0
const DIHEDRAL := 4.0 * PI / 180.0


static func atmosphere(height: float) -> Dictionary:
	var rho := Flight.density(height)
	var temp := 288.15 - 0.0065 * clampf(height, 0.0, 11000.0)
	return {"density": rho, "sound_mps": sqrt(1.4 * 287.05 * temp),
		"pressure_pa": rho * 287.05 * temp, "temperature_k": temp}


static func dynamic_pressure(rho: float, speed: float) -> float:
	return 0.5 * rho * speed * speed


# The illustrative high-lift section blends onto a separated flat-plate
# response, with additional profile drag around the transonic regime.
static func wing(alpha: float, flaps: float, mach: float, aileron := 0.0) -> Dictionary:
	var slope := 4.8 + 0.5 * smoothstep(0.35, 0.8, mach)
	var attached := 0.34 + slope * clampf(alpha, -STALL, STALL) + 0.72 * flaps + 0.42 * aileron
	var separation := smoothstep(STALL, STALL + 0.17, absf(alpha))
	var cl := lerpf(attached, 0.84 * sin(2 * alpha), separation)
	var cd := 0.018 + 0.053 * cl * cl + flaps * (0.03 + 0.046 * flaps * flaps)
	cd += 0.095 * smoothstep(0.62, 1.04, mach) + 1.48 * separation * pow(sin(alpha), 2)
	return {"cl": cl, "cd": cd}


static func _add(out: Dictionary, point: Array, force: Array) -> void:
	Axes.accumulate(out.force, force)
	Axes.accumulate(out.moment, Axes.cross(point, force))


static func _panel(out: Dictionary, s: Dictionary, flow: Array, omega: Array,
		point: Array, side: int, p: Dictionary) -> void:
	var local := Axes.add(flow, Axes.cross(omega, point))
	var speed := Axes.norm(local)
	if speed <= 0.0:
		return
	var dihedral := side * DIHEDRAL
	var sy := -sin(dihedral)
	var sz := cos(dihedral)
	var normal: float = local[1] * sy + local[2] * sz
	var planar := sqrt(local[0] * local[0] + normal * normal)
	var alpha := atan2(-normal, local[0])
	var q: float = dynamic_pressure(p.density, planar)
	var lift: float
	var drag: float
	if side == 0:
		# The horizontal tail encounters wing downwash and the elevator.
		var tail: float = alpha - 0.28 * out.alpha_rad - 0.05 - 0.38 * s.elevator
		var cl := 1.7 * sin(2.0 * tail)
		lift = q * s.design.tail_m2 * cl
		drag = q * s.design.tail_m2 * (0.016 + 0.064 * cl * cl)
	else:
		var section := wing(alpha, s.flaps, speed / p.sound_mps, s.aileron * side)
		lift = q * s.design.wing_m2 * 0.5 * section.cl
		drag = q * s.design.wing_m2 * 0.5 * section.cd
		out.stalled = out.stalled or absf(alpha) > STALL
	var k := lift / planar if planar > 0.0 else 0.0
	var force := [-normal * k - drag * local[0] / speed,
		k * local[0] * sy - drag * local[1] / speed, k * local[0] * sz - drag * local[2] / speed]
	out.lift_n += lift
	out.drag_n += drag
	_add(out, point, force)


static func _fin(out: Dictionary, s: Dictionary, flow: Array, omega: Array, p: Dictionary) -> void:
	var point := [-4.6, 0.0, 1.05]
	var local := Axes.add(flow, Axes.cross(omega, point))
	var speed := Axes.norm(local)
	if speed <= 0.0:
		return
	var planar := sqrt(local[0] * local[0] + local[1] * local[1])
	var beta := atan2(local[1], local[0])
	var cy := -1.55 * sin(2.0 * (beta - 0.38 * s.rudder))
	var q_area: float = dynamic_pressure(p.density, planar) * s.design.fin_m2
	var side := q_area * cy / planar if planar > 0.0 else 0.0
	var drag := q_area * (0.018 + 0.06 * cy * cy)
	out.drag_n += drag
	_add(out, point, [-side * local[1] - drag * local[0] / speed,
		side * local[0] - drag * local[1] / speed, -drag * local[2] / speed])


static func loads(s: Dictionary, flow: Array, omega: Array, height: float) -> Dictionary:
	var speed := Axes.norm(flow)
	var p := atmosphere(height)
	var q: float = dynamic_pressure(p.density, speed)
	var out := {"force": [0.0, 0.0, 0.0], "moment": [0.0, 0.0, 0.0],
		"airspeed_mps": speed, "air_density": p.density, "mach": speed / p.sound_mps,
		"alpha_rad": atan2(-flow[2], flow[0]) if speed > 0.0 else 0.0,
		"beta_rad": asin(clampf(flow[1] / speed, -1.0, 1.0)) if speed > 0 else 0.0,
		"dynamic_pressure_pa": q, "lift_n": 0.0, "drag_n": 0.0, "stalled": false}
	if p.density == 0.0:
		return out
	for side in [-1, 1]:
		_panel(out, s, flow, omega, [0.08, side * s.design.span_m * 0.23, 0.65], side, p)
	_panel(out, s, flow, omega, [-4.6, 0.0, 0.8], 0, p)
	_fin(out, s, flow, omega, p)
	if speed > 0:
		var area: float = s.design.drag_m2 + 0.65 * s.gear + 5.0 * pow(sin(out.beta_rad), 2)
		if not s.engine_ok:
			area += 0.7
		var drag := area * q
		out.drag_n += drag
		out.force = Axes.add(out.force, flow, -drag / speed)
	return out
