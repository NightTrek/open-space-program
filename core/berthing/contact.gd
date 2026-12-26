extends RefCounted
## Contact acts at one shared point. A pair of opposite impulses there
## changes the velocities at both centres and both angular momenta.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F


static func _lever(body: Craft, s: Dictionary, point: Array, axis: Array, remaining: float) -> Dictionary:
	var axis_local := F.rotate(F.conjugate(s.attitude_q), axis)
	var arm := F.add(F.add(point, s.position_m, -1.0), s.velocity_mps, remaining)
	var r := F.rotate(F.conjugate(s.attitude_q), arm)
	var torque := F.cross(r, axis_local)
	var angular := F.apply(body._mass.inverse, torque)
	var speed := F.dot(s.velocity_mps, axis) + F.dot(torque, s.angular_rps)
	return {"inverse": 1.0 / s.mass_kg + F.dot(angular, torque), "spin": angular, "speed": speed}


static func _apply(body: Craft, axis: Array, spin: Array, impulse: float, remaining: float) -> void:
	var s := body.state
	var dv := F.scale(axis, impulse / s.mass_kg)
	var dw := F.scale(spin, impulse)
	s.velocity_mps = F.add(s.velocity_mps, dv)
	s.angular_rps = F.add(s.angular_rps, dw)
	if remaining > 0.0:
		# Only the post-impact fraction of the tick sees the new velocity.
		s.position_m = F.add(s.position_m, dv, remaining)
		var momentum := F.rotate(s.attitude_q, F.add(F.apply(body._mass.tensor, s.angular_rps), s.wheel_nms))
		s.attitude_q = F.spin(s.attitude_q, dw, remaining)
		var rotated := F.rotate(F.conjugate(s.attitude_q), momentum)
		s.angular_rps = F.apply(body._mass.inverse, F.add(rotated, s.wheel_nms, -1.0))
	s.coast = {}
	body._readouts()


static func impulse(a: Craft, b: Craft, v: Dictionary, prescribed: bool, restitution: float,
		release_j := 0.0, remaining := 0.0, projected := {}) -> Dictionary:
	var axis: Array = v.b.normal
	var delta := F.add(v.b.position_m, v.a.position_m, -1.0)
	var ratio: float = v.a.radius_m / (v.a.radius_m + v.b.radius_m)
	var point := F.add(v.a.position_m, delta, ratio)
	var velocity := F.add(v.a.velocity_mps, F.add(v.b.velocity_mps, v.a.velocity_mps, -1.0), ratio)
	point = F.add(point, velocity, -remaining)
	var left := _lever(a, a.state, point, axis, remaining)
	var right := _lever(b, projected if projected else b.state, point, axis, remaining)
	var inverse: float = left.inverse + (0.0 if prescribed else right.inverse)
	var speed: float = left.speed - right.speed
	var amount: float = (1.0 + restitution) * maxf(0.0, -speed) / inverse
	if release_j > 0.0:
		amount = (sqrt(speed * speed + 2.0 * inverse * release_j) - speed) / inverse
	_apply(a, axis, left.spin, amount, remaining)
	if not prescribed:
		_apply(b, axis, right.spin, -amount, remaining)
	return {"ns": amount, "energy_j": amount * (speed + 0.5 * amount * inverse)}


static func envelope(v: Dictionary, fraction: float) -> Dictionary:
	var radius_error := absf(v.a.radius_m - v.b.radius_m)
	var rim: float = maxf(v.a.radius_m, v.b.radius_m)
	var skew := 2.0 * rim * sin(0.5 * deg_to_rad(v.alignment_deg))
	var margin: float = v.capture_m - radius_error - v.lateral_m - skew
	# A linear soft buffer reaches a fraction of the collar's axial
	# load rating at full stroke. Misalignment reduces available travel.
	var energy: float = 0.5 * fraction * v.axial_n * pow(maxf(0.0, margin), 2) / v.capture_m
	return {"margin_m": margin, "capacity_j": energy}


static func crossing(before: Dictionary, after: Dictionary, dt: float) -> Dictionary:
	if before.gap_m < 0.0 or after.gap_m > 0.0 or before.gap_m <= after.gap_m:
		return {}
	var alpha: float = before.gap_m / (before.gap_m - after.gap_m)
	var x := lerpf(before.right_m, after.right_m, alpha)
	var z := lerpf(before.up_m, after.up_m, alpha)
	return {"lateral_m": sqrt(x * x + z * z), "remaining": dt * (1.0 - alpha)}
