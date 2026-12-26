extends RefCounted
## Solve symmetric, quasi-steady flight at a requested true airspeed.
## Forces come from the mounted parts, with a trial flow and steady engine
## spool on a detached observation. The actual engine retains its lag.
const Craft = preload("res://core/rigid/craft.gd")
const AirData = preload("res://core/aeronautics/air_data.gd")
const F = Craft.F
const EPS := 0.001

var _craft: Craft
var _s: Dictionary
var _air: Dictionary
var _speed: float
var _power := Vector3.ZERO
var _arm := Vector3.ZERO
var _lift_n := 0.0
var _climb_n := 0.0


func _prepare(craft: Craft, speed: float, options: Dictionary) -> bool:
	if not is_finite(speed) or speed <= 0.0 or not craft or craft.state.is_empty():
		return false
	for field in ["climb_mps", "bank_deg", "flap", "gear", "altitude_m"]:
		if options.has(field) and not F.number(options[field]):
			return false
	var source := craft.state
	_craft = craft
	_speed = speed
	_s = source.duplicate()
	_s.controls = source.controls.duplicate()
	for key in ["flap", "gear"]:
		if options.has(key):
			_s.controls[key] = options[key]
	if not Craft._controls_valid(_s.controls):
		return false
	var radius: float = source.environment.radius_m + options.get("altitude_m", source.altitude_m)
	var climb: float = options.get("climb_mps", 0.0)
	var level := cos(deg_to_rad(options.get("bank_deg", 0.0)))
	if radius <= 0.0 or absf(climb) > speed or level <= 1e-12:
		return false
	var spin: Array = source.environment.rotation_rps
	var up := F.scale(source.position_m, 1.0 / F.norm(source.position_m))
	_s.position_m = F.scale(up, radius)
	_s.angular_rps = F.rotate(F.conjugate(source.attitude_q), spin)
	var centre := F.add(F.cross(spin, _s.position_m), source.environment.wind_mps)
	_s.velocity_mps = F.add(centre, up, speed)
	_air = Craft.O.sample(_s)
	if _air.rho <= 0.0:
		return false
	var groups := Craft.Propulsion.demand(craft._layout.feed, {"throttle": 1.0}, _air, craft._library)
	for g in groups.values():
		if g.stock <= 0.0:
			continue
		for m in g.motors:
			var vectors := Craft.Propulsion._vector(m, craft._mass.at, Vector3.ZERO)
			var force: Vector3 = vectors[1] * m.perf.thrust_n
			_power += force
			_arm += vectors[0].cross(force)
	var weight: float = source.mass_kg * source.environment.mu / (radius * radius)
	_climb_n = weight * climb / speed
	_lift_n = weight * sqrt(maxf(0.0, 1.0 - (climb / speed) ** 2)) / level
	return true


func _trial(alpha: float, pitch: float) -> Dictionary:
	var direction := Vector3(0, cos(alpha), -sin(alpha))
	var top := Vector3.RIGHT.cross(direction)
	_air.flow = direction * _speed
	var aero := Craft.Airframe.forces(_craft._layout.members, _craft._mass, _s, _air, Vector3(pitch, 0, 0), 0.0)
	var drag: float = -aero.force.dot(direction)
	var full := _power.dot(direction)
	var request := (drag + _climb_n) / full if full > 0 else 0.0
	var throttle := clampf(request, 0.0, 1.0)
	var lift: float = top.dot(aero.force)
	var force := lift + top.dot(_power) * throttle
	var moment: float = aero.torque.x + _arm.x * throttle
	return {"alpha": alpha, "pitch": pitch, "throttle": throttle,
		"requested_throttle": request, "lift_n": lift, "drag_n": drag, "max_n": full,
		"vertical_n": force - _lift_n, "moment_nm": moment, "excess_n": full * throttle - drag - _climb_n}


func _solve(wing: Dictionary) -> Dictionary:
	var slope: float = _air.dynamic * wing.slope_m2
	var cap: float = wing.peak_rad if wing.peak_rad > 0.0 else PI * 0.5
	var estimate := minf(_lift_n / slope, cap) if slope > 0.0 else 0.0
	var base := _trial(estimate, 0.0)
	var precision := maxf(0.01, absf(_lift_n) * 1e-6)
	for i in 10:
		if absf(base.vertical_n) < precision and absf(base.moment_nm) < precision:
			break
		var along := _trial(base.alpha + EPS, base.pitch)
		var across := _trial(base.alpha, base.pitch + EPS)
		var a: float = along.vertical_n - base.vertical_n
		var b: float = across.vertical_n - base.vertical_n
		var c: float = along.moment_nm - base.moment_nm
		var d: float = across.moment_nm - base.moment_nm
		var determinant := a * d - b * c
		if determinant == 0.0:
			break
		var da: float = EPS * (b * base.moment_nm - d * base.vertical_n) / determinant
		var dp: float = EPS * (c * base.vertical_n - a * base.moment_nm) / determinant
		var trial := _trial(clampf(base.alpha + da, -cap, cap), clampf(base.pitch + dp, -1.0, 1.0))
		if trial == base:
			break
		base = trial
	base.converged = absf(base.vertical_n) <= precision and absf(base.moment_nm) <= precision \
		and absf(base.excess_n) <= precision
	base.incidence_deg = rad_to_deg(base.alpha)
	base.speed_mps = _speed
	return base


static func solve(craft: Craft, speed_mps: float, options := {}, wing := {}) -> Dictionary:
	var trim = new()
	if not trim._prepare(craft, speed_mps, options):
		return {}
	return trim._solve(wing if wing else AirData.profile(craft))
