extends RefCounted
## Instantaneous unpowered two-body forecast. All inertial and orbital
## quantities remain scalar doubles. No solver state is modified or retained.

const F = preload("res://core/rigid/frame.gd")
const Orbit = preload("res://core/rigid/orbit.gd")
const Universal = preload("res://core/flight/escape.gd")
const ATMOSPHERE_M := Orbit.Flight.ATMOSPHERE_M

var kind := ""
var events := {}
var span_s := 0.0
## epoch_s remains in the input clock for local burn schedules.
## world_s includes any launch offset for body-fixed coordinates.
var epoch_s := 0.0
var world_s := 0.0
var inclination_deg: Variant
var eccentricity: Variant
var period_s: Variant
var apo_m: Variant
var peri_m: Variant
var radius_m := 0.0
var angular := []
var initial := {}
var normal := []
var atmosphere := false
var solid := false

var _p := []
var _v := []
var _root := 0.0
var _h := 0.0
var _peri := 0.0
var _alpha := 0.0
var _beta := 0.0
var _p_axis := []
var _q_axis := []
var _origin_x := 0.0
var _origin_t := 0.0
var _stop := INF


func read(s: Dictionary, launch_epoch_s := 0.0) -> bool:
	return _read(s, launch_epoch_s, false)


## A range forecast already knows the solved world epoch. Keep that
## value exact even when a large local flight age would lose precision.
func read_at_epoch(s: Dictionary, solved_epoch_s: float) -> bool:
	return _read(s, solved_epoch_s, true)


func _read(s: Dictionary, clock_s: float, absolute: bool) -> bool:
	kind = ""
	events = {}
	_stop = INF
	span_s = 0.0
	period_s = null
	apo_m = null
	peri_m = null
	eccentricity = null
	inclination_deg = null
	initial = {}
	if not F.valid(s.get("position_m")) or not F.valid(s.get("velocity_mps")):
		return false
	var env := Orbit.environment(s.get("environment"))
	if env.is_empty():
		return false
	if s.has_all(["tick","hz"]):
		if not F.number(s.tick) or not F.number(s.hz) or s.hz <= 0.0:
			return false
		epoch_s = s.tick / float(s.hz)
	else:
		if not F.number(s.get("elapsed_s",0.0)):
			return false
		epoch_s = s.get("elapsed_s",0.0)
	world_s = clock_s if absolute else clock_s + epoch_s
	if not is_finite(epoch_s) or not is_finite(world_s):
		return false
	_p = s.position_m.duplicate()
	_v = s.velocity_mps.duplicate()
	var r := F.norm(_p)
	if r <= 0.0 or not is_finite(r):
		return false
	radius_m = env.radius_m
	angular = env.rotation_rps.duplicate()
	solid = env.surface
	atmosphere = env.density_kg_m3 > 0.0
	_root = sqrt(env.mu)
	var radial := F.scale(_p,1.0/r)
	var h := F.cross(_p,_v)
	_h = F.norm(h)
	if _h > 0.0:
		normal = F.scale(h,1.0/_h)
		inclination_deg = rad_to_deg(acos(clampf(-normal[0],-1,1)))
	else:
		var pole := [-1.0,0.0,0.0] if absf(radial[0]) < 0.9 else [0.0,0.0,1.0]
		var line := F.cross(radial,F.cross(pole,radial))
		normal = F.scale(line,1.0/F.norm(line))
	initial = _sample(_p.duplicate(),_v.duplicate(),0.0)
	if s.get("phase","") in ["pad","runway","secured"] or s.get("contact_count",0)>0:
		kind = "Grounded"
		return true
	if _root == 0.0:
		_linear(r)
		return true
	_alpha = 2.0/r - F.dot(_v,_v)/env.mu
	if absf(_alpha)*r <= 8.0*Universal.EPS:
		_alpha = 0.0
	_beta = sqrt(absf(_alpha))
	var radial_speed := F.dot(_p,_v)/r
	var eccentric := F.add(F.scale(F.cross(_v,h),1.0/env.mu),radial,-1.0)
	# A small cancellation residue along the pole would be amplified
	# when normalizing a near-circular periapsis axis. Preserve h's plane.
	if _h > 0.0:
		eccentric = F.add(eccentric, normal, -F.dot(eccentric, normal))
	var e := F.norm(eccentric)
	if _alpha == 0.0:
		e = 1.0
	if _alpha > 0.0:
		period_s = TAU/(_root*_alpha*_beta)
	# Suppress a meaningless periapsis axis for a roundoff-level residual.
	if e <= 32.0*Universal.EPS:
		kind = "Circular"
		eccentricity = 0.0
		_peri = r
		_p_axis = radial
		_origin_x = 0.0
		_origin_t = 0.0
		apo_m = r-radius_m
		peri_m = apo_m
		span_s = period_s
		if solid and r<=radius_m:
			_stop = 0.0
			span_s = 0.0
			_event("CONTACT",0.0)
	else:
		kind = "Ellipse" if _alpha>0.0 else ("Parabola" if _alpha==0.0 else "Hyperbola")
		eccentricity = e
		_peri = _h*_h/(env.mu*(1.0+e))
		peri_m = _peri-radius_m
		if _alpha>0.0:
			apo_m = (1.0+e)/_alpha-radius_m
		_p_axis = F.scale(eccentric,1.0/F.norm(eccentric))
		_origin_x = r*radial_speed/(_root*e)
		if _alpha < 0.0:
			_origin_x = asinh(_beta*_origin_x)/_beta
		elif _alpha > 0.0:
			if e < 0.5:
				# At small eccentricity subtracting periapsis from r and
				# dividing by e destroys the precision of the bearing.
				var cosine := F.dot(_p_axis,radial)
				var sine := F.dot(normal,F.cross(_p_axis,radial))
				_origin_x = atan2(sqrt(1.0-e*e)*sine,cosine+e)/_beta
			else:
				_origin_x = atan2(_beta*_origin_x,1.0-_alpha*(r-_peri)/e)/_beta
		_origin_t = _time(_origin_x)
	_q_axis = F.cross(normal,_p_axis)
	if e > 32.0*Universal.EPS:
		_forecast(r)
	return true


func _time(x: float) -> float:
	return Universal._time(x,_peri,eccentricity,_alpha,_beta)/_root


func _next(from_peri: float) -> float:
	var until := from_peri-_origin_t
	if until < 0.0 and period_s != null:
		until += period_s
	return until if until >= 0.0 else INF


func _crossing(radius: float, outbound: bool) -> float:
	# A state exactly on a boundary can invert to a slightly negative
	# delay and silently skip an exit until the next complete orbit.
	if radius == initial.altitude_m+radius_m and outbound == (F.dot(_p,_v)>0.0):
		return 0.0
	if radius < _peri or (apo_m != null and radius>apo_m+radius_m):
		return INF
	var t := Universal._entry(radius,_peri,eccentricity,_alpha,_beta)/_root
	return _next(t if outbound else -t)


func _event(name: String, t: float) -> void:
	if not is_finite(t) or t < 0.0 or t > _stop:
		return
	var value := at(t)
	if not value.is_empty():
		events[name] = value


func _forecast(r: float) -> void:
	if solid:
		var arrived := r <= radius_m and F.dot(_p,_v) <= 0.0
		_stop = 0.0 if arrived else _crossing(radius_m,false)
		_event("CONTACT",_stop)
	elif _h == 0.0:
		# The point-mass field itself is singular at the centre.
		_stop = _next(0.0)
	if atmosphere:
		_event("ENTRY",_crossing(radius_m+ATMOSPHERE_M,false))
		_event("EXIT",_crossing(radius_m+ATMOSPHERE_M,true))
	if period_s != null:
		_event("AP",_next(period_s*0.5))
	if _peri > 0.0:
		_event("PE",_next(0.0))
	if is_finite(_stop):
		span_s = _stop
	elif period_s != null:
		span_s = period_s
	else:
		# No finite orbital period. Default to the outbound crossing of
		# twice the present radius. The viewer can request any other span.
		span_s = _crossing(2.0*r,true)


func _linear(r: float) -> void:
	kind = "Linear"
	var vv := F.dot(_v,_v)
	if vv == 0.0:
		return
	var approach := -F.dot(_v,_p)/vv
	var minimum := F.norm(F.add(_p,_v,approach))
	if solid and minimum<=radius_m and approach>=0.0:
		_stop = maxf(0.0,approach - sqrt((radius_m-minimum)*(radius_m+minimum)/vv))
		_event("CONTACT",_stop)
	var limit := radius_m + ATMOSPHERE_M
	if atmosphere and minimum<=limit:
		var half := sqrt((limit-minimum)*(limit+minimum)/vv)
		_event("ENTRY",approach-half)
		_event("EXIT",approach+half)
	span_s = _stop if is_finite(_stop) else r/sqrt(vv)


# Vela north is -X. The +Y launch meridian faces east along -Z at epoch zero.
func geographic(p: Array, seconds: float) -> Array:
	var fixed := p
	if angular[0]!=0.0 or angular[1]!=0.0 or angular[2]!=0.0:
		var q := F.spin(F.IDENTITY,angular,-(world_s+seconds))
		fixed = F.rotate(q,p)
	var equator := sqrt(fixed[1]*fixed[1] + fixed[2]*fixed[2])
	# At a pole use the same zero meridian as the local instruments.
	# Undoing a tilted rotation leaves roundoff on either equatorial axis.
	var lon := atan2(-fixed[2], fixed[1]) if equator > 32.0 * Universal.EPS * absf(fixed[0]) else 0.0
	return [lon, atan2(-fixed[0], equator)]


func _sample(p: Array, v: Array, seconds: float) -> Dictionary:
	var ll := geographic(p,seconds)
	return {"time_s":seconds, "position_m":p, "velocity_mps":v, "speed_mps":F.norm(v),
		"altitude_m":F.norm(p)-radius_m, "lon_rad":ll[0], "lat_rad":ll[1]}


# X and Y in the orbital plane are peri−U2 and h·U1/√μ. Differentiate
# using dt/dx = r/√μ to recover velocity without finite differences.
func _point(x: float, seconds: float) -> Dictionary:
	var u := Universal._u1(x,_alpha,_beta)
	var w := Universal._u2(x,_alpha,_beta)
	var r: float = _peri + eccentricity*w
	if r == 0.0:
		return {}
	var p := _plane(_peri-w,_h*u/_root)
	var v := _plane(-_root*u/r,_h*(1.0-_alpha*w)/r)
	return _sample(p,v,seconds)


func _plane(a: float, b: float) -> Array:
	return [_p_axis[0]*a+_q_axis[0]*b,_p_axis[1]*a+_q_axis[1]*b,_p_axis[2]*a+_q_axis[2]*b]


func _anomaly(seconds: float, continuous := false) -> float:
	var t := _origin_t + seconds
	var turns := 0.0
	if period_s != null:
		# Reduce before adding the starting phase. A long parking wait
		# otherwise loses the fraction that determines the ejection azimuth.
		var remainder := fmod(seconds, period_s)
		if continuous:
			turns = roundf((seconds - remainder) / period_s)
		t = _origin_t + remainder
		if t >= 0.5 * period_s:
			t -= period_s
			turns += 1.0
		elif t < -0.5 * period_s:
			t += period_s
			turns -= 1.0
	var x := t*_root/_peri if eccentricity == 0.0 else Universal._solve(t*_root,_peri,eccentricity,_alpha,_beta)
	return x + turns*TAU/_beta if continuous and turns != 0.0 else x


func at(seconds: float) -> Dictionary:
	if kind.is_empty() or not is_finite(seconds) or seconds > _stop:
		return {}
	if seconds == 0.0:
		return initial.duplicate(true)
	if kind == "Grounded":
		return {}
	if kind == "Linear":
		return _sample(F.add(_p,_v,seconds),_v.duplicate(),seconds)
	return _point(_anomaly(seconds),seconds)


func horizon(requested_s := 0.0) -> float:
	if kind.is_empty() or kind=="Grounded":
		return 0.0
	return minf(_stop,requested_s) if requested_s>0.0 else span_s


# Uniform anomaly spacing resolves a sharp periapsis better than a fixed
# time grid. Screen samples and event times share the exact same conic.
func curve(steps: int, horizon_s := 0.0, turns := 0.0) -> Array:
	if kind.is_empty():
		return []
	var offset := 0.0
	if period_s != null:
		offset = floorf(turns)*period_s
	var out := [at(offset)]
	var stop := horizon(horizon_s)-offset
	if stop<=0.0 or not is_finite(stop) or steps<=0 or kind=="Grounded":
		return out
	if kind=="Linear":
		for i in range(1,steps+1):
			out.append(at(stop*(float(i)/steps)))
		return out
	var end := _anomaly(stop,true)
	for i in range(1,steps):
		var x := lerpf(_origin_x,end,float(i)/steps)
		var point := _point(x,offset+(_time(x)-_origin_t))
		if point:
			out.append(point)
	var last := _point(end,offset+stop)
	if last:
		out.append(last)
	return out


## Next crossing of a sphere in the current primary's frame, in SI seconds.
## A circular orbit coincident with the sphere has no isolated crossing.
func crossing_time(radius: float, outbound: bool) -> float:
	if eccentricity == null or eccentricity == 0.0 or radius <= 0.0 or not is_finite(radius):
		return INF
	var t := _crossing(radius, outbound)
	return t if t <= _stop else INF


## When a ray in the orbital plane next intersects the physical branch.
## Use the same universal anomaly as position/velocity propagation, including
## at e = 1. Reject rays past contact, in the past or beyond an asymptote.
func on_ray(direction: Array) -> Dictionary:
	if eccentricity == null or _h == 0.0 or not F.valid(direction):
		return {}
	var length := F.norm(direction)
	if length == 0.0 or absf(F.dot(normal, direction)) > 64.0 * Universal.EPS * length:
		return {}
	var ray := F.scale(direction, 1.0 / length)
	var radial := F.scale(_p, 1.0 / F.norm(_p))
	if F.norm(F.add(ray, radial, -1.0)) <= 64.0 * Universal.EPS:
		return at(0.0)
	var sine := F.dot(ray, _q_axis)
	var cosine := F.dot(ray, _p_axis)
	var x: float
	if _alpha > 0.0:
		x = atan2(_beta * _h / _root * sine, eccentricity + cosine) / _beta
	else:
		var extent: float = 1.0 + eccentricity * cosine
		if extent <= 0.0:
			return {}
		x = _h * sine / (_root * extent)
		if _alpha < 0.0:
			x = asinh(_beta * x) / _beta
	return at(_next(_time(x)))
