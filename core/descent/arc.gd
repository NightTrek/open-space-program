extends RefCounted
## Analytic inverse of a ballistic descent from an apocentre. The result
## seeds the first finite deorbit burn. It never writes a flight state.
const G = preload("res://core/maneuvers/geometry.gd")
const Ground = preload("res://core/descent/ground.gd")
const F = G.F
var target := {}
var _frame := {}
var _r := 0.0
var _radius := 0.0
var _mu := 0.0
var _spin := []
var _epoch := 0.0


func prepare(point: Dictionary, environment: Dictionary, site: Dictionary, epoch_s: float) -> bool:
	if not F.valid(point.get("position_m")) or not F.valid(point.get("velocity_mps")):
		return false
	if not F.number(site.get("lat_rad")) or not F.number(site.get("lon_rad")):
		return false
	if not F.number(environment.get("radius_m")) or not F.number(environment.get("mu")):
		return false
	if not F.valid(environment.get("rotation_rps")) or not is_finite(epoch_s):
		return false
	target = Ground.site(site.lat_rad, site.lon_rad)
	_r = F.norm(point.position_m)
	_radius = environment.radius_m
	_mu = environment.mu
	if not target or not is_finite(_r) or _r <= _radius or _radius <= 0.0 or _mu <= 0.0:
		return false
	_frame = G.axes(point.position_m, point.velocity_mps)
	_spin = environment.rotation_rps.duplicate()
	_epoch = epoch_s
	return true


# Let k = 1 - cos(sweep), evaluated from the chord to retain small angles.
# For release radius r, impact radius R and h = (r - R)/R the conic equation
# gives e = h/(h+k) and v_t² = (mu/r) k/(h+k). Resolve the unique short arc
# in inertial axes. At the antipode prograde is one of infinitely many arcs.
func _shot(place: Dictionary, arrival_s: float) -> Dictionary:
	var end := F.rotate(F.spin(F.IDENTITY, _spin, arrival_s), place.up)
	var start: Array = _frame.outward
	var chord := F.add(end, start, -1.0)
	var k := 0.5*F.dot(chord, chord)
	var h := (_r - _radius)/_radius
	var speed := sqrt((_mu/_r) * k/(h+k))
	var sweep := F.cross(start, end)
	var direction: Array = G.unit(F.cross(sweep, start)) if F.norm(sweep) > Ground.ROUND else _frame.forward
	var e := h/(h+k)
	var a := _r/(1.0+e)
	var anomaly := acos(clampf((1.0-h-k)/(1.0+h), -1.0, 1.0))
	var dt := (anomaly + e*sin(anomaly)) * sqrt(a*a*a/_mu)
	return {"velocity_mps": F.scale(direction, speed), "arrival_s": _epoch + dt}


func seed() -> Dictionary:
	# Solve for the moving target at arrival. A first inbound crossing
	# occurs between release and the limiting half ellipse with periapsis R.
	var a := 0.5*(_r+_radius)
	var left := _epoch
	var right := left + PI*sqrt(a*a*a/_mu)
	while true:
		var mid := left + (right-left)*0.5
		var shot := _shot(target, mid)
		if mid <= left or mid >= right or mid == shot.arrival_s:
			return shot
		if mid < shot.arrival_s:
			left = mid
		else:
			right = mid
	return {}


func correction(impact: Dictionary, arrival_s: float) -> Array:
	# Compare the inverse velocities at one physical arrival time. This
	# includes the observed effect of turning, braking and propellant loss.
	return F.add(_shot(target, arrival_s).velocity_mps, _shot(impact, arrival_s).velocity_mps, -1.0)


func miss(impact: Dictionary, arrival_s: float) -> Dictionary:
	# The almost-stationary post-impact velocity has no reliable heading.
	# Use the release plane, transported into fixed axes at the actual
	# touchdown epoch. North supplies a tangent at either orbit pole.
	var normal := F.rotate(F.spin(F.IDENTITY, _spin, -arrival_s), _frame.normal)
	var fixed := {"radius_m": _radius, "rotation_rps": F.ZERO}
	var point := {"position_m": F.scale(impact.up, _radius), "velocity_mps": F.ZERO}
	var here := Ground.sample(point, fixed, 0.0)
	var course := F.cross(normal, here.up)
	var unique := F.norm(course) > Ground.ROUND
	if unique:
		here.forward = G.unit(course)
		here.right = F.cross(here.forward, here.up)
	var miss := Ground.offset(here, target)
	miss.axes = "release" if unique else "north"
	return miss
