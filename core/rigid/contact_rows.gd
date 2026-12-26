extends RefCounted
## Transient contact rows for one actual physical step. Directions, arms and
## velocity deltas have the solver's Vector3 precision. Scalar multipliers
## and inverse mass entries retain binary64 precision.
var points := PackedVector3Array()
var parts := PackedInt64Array()
var n := PackedVector3Array()
var delta := PackedVector3Array()
var lever := PackedVector3Array()
var turn := PackedVector3Array()
var inverse := PackedFloat64Array()
var target := PackedFloat64Array()
var gamma := PackedFloat64Array()
var mu := PackedFloat64Array()
var impulse := PackedFloat64Array()

var sprung := false
var lever_sum := Vector3.ZERO
var _kg: float
var _inverse_mass: float
var _xx: float
var _yy: float
var _zz: float
var _xy: float
var _xz: float
var _yz: float


func _init(mass: Dictionary) -> void:
	_kg = mass.kg
	_inverse_mass = 1.0 / _kg
	var t: Array = mass.inverse
	_xx = t[0]
	_yy = t[1]
	_zz = t[2]
	_xy = t[3]
	_xz = t[4]
	_yz = t[5]


func _axis(r: Vector3, direction: Vector3, speed: float, compliance: float, friction: float) -> void:
	var arm := r.cross(direction)
	# Same symmetric tensor product as F.apply. Only the result is
	# rounded to a vector. A Basis would round the coefficients first.
	var x := arm.x
	var y := arm.y
	var z := arm.z
	var rate := Vector3(_xx * x + _xy * y + _xz * z,
		_xy * x + _yy * y + _yz * z, _xz * x + _yz * y + _zz * z)
	n.append(direction)
	delta.append(direction / _kg)
	lever.append(arm)
	turn.append(rate)
	inverse.append(_inverse_mass + arm.dot(rate) + compliance)
	target.append(speed)
	gamma.append(compliance)
	mu.append(friction)
	impulse.append(0.0)


func add(row: Dictionary, point: Vector3, r: Vector3, up: Vector3, gap: float,
		controls: Dictionary, dt: float, tracing: bool) -> void:
	var gear: Dictionary = row.d.gear
	var forward: Vector3 = row.b.y if not gear.is_empty() else Vector3.UP
	var tangent := up.cross(forward)
	if tangent.length_squared() < 1e-10:
		tangent = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK)
	tangent = tangent.normalized()
	var speed := 0.0
	var compliance := 0.0
	var along := 0.65
	var across := 0.65
	if not gear.is_empty():
		speed = -gap / dt
		var stiffness: float = gear.spring_n_m
		var b: float = gear.damper_ns_m + dt * stiffness
		if b > 0.0:
			compliance = 1.0 / (dt * b)
			speed = -gap * stiffness / b
			sprung = sprung or compliance > 0.0
		along = lerpf(gear.rolling_mu, gear.brake_mu, controls.brake)
		across = gear.lateral_mu
	points.append(point)
	if tracing:
		parts.append(row.r.id)
	_axis(r, up, speed, compliance, 0.0)
	lever_sum += lever[-1]
	_axis(r, tangent, 0.0, 0.0, across)
	_axis(r, tangent.cross(up), 0.0, 0.0, along)


# The first row per point is unilateral support. Both tangents see the
# normal multiplier that was just solved on this same pass.
func iterate(motion) -> void:
	var v: Vector3 = motion.v
	var w: Vector3 = motion.w
	var count := impulse.size()
	for pass_id in 10:
		var normal := 0.0
		for i in count:
			var lateral := i % 3 != 0
			var upper := mu[i] * normal if lateral else INF
			var lower := -upper if lateral else 0.0
			var current := n[i].dot(v) + lever[i].dot(w)
			var prior := impulse[i]
			var step := (target[i] - current - gamma[i] * prior) / inverse[i]
			var accepted := clampf(prior + step, lower, upper)
			var amount := accepted - prior
			impulse[i] = accepted
			if not lateral:
				normal = accepted
			v += delta[i] * amount
			w += turn[i] * amount
	motion.v = v
	motion.w = w
