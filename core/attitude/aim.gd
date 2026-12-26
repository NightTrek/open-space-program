extends RefCounted
## Inertial reference frames and local steering errors. +Y looks out the
## nose and +Z is dorsal. All propagation and angle math use scalar doubles.
const F = preload("res://core/rigid/frame.gd")
const O = preload("res://core/rigid/orbit.gd")
const MODES := ["hold", "prograde", "retrograde", "radial", "inward", "normal", "antinormal", "target"]
const X := [1.0, 0.0, 0.0]
const Y := [0.0, 1.0, 0.0]
const Z := [0.0, 0.0, 1.0]


static func unit_q(value: Variant) -> bool:
	return F.valid(value, 4) and absf(F.dot(value, value) + value[3] * value[3] - 1.0) <= 1e-8


## Minimum local rotation of the nose. At the antipode either half turn
## is equally short. Choose the positive pitch axis deterministically.
static func _swing(local: Array) -> Array:
	var axis := F.cross(Y, local)
	var sine := F.norm(axis)
	if sine == 0.0:
		return F.scale(X, PI) if local[1] < 0.0 else F.ZERO
	return F.scale(axis, atan2(sine, local[1]) / sine)


static func _face(previous: Array, nose: Array, dorsal: Array) -> Array:
	# Parallel transport preserves roll for sightlines and vertical flight.
	var local := F.rotate(F.conjugate(previous), nose)
	var pose := F.spin(previous, _swing(local), 1.0)
	if dorsal == F.ZERO:
		return pose
	var top := F.rotate(F.conjugate(pose), dorsal)
	if sqrt(top[0] * top[0] + top[2] * top[2]) <= 1e-14 * F.norm(top):
		return pose
	return F.spin(pose, Y, atan2(top[0], top[2]))


## Relative state already expressed in the chaser's translational frame.
## Return an empty result if a requested direction is undefined.
static func goal(s: Dictionary, run: Dictionary, target := {}) -> Dictionary:
	var p: Array = s.position_m
	var v: Array = s.velocity_mps
	var nose := F.ZERO
	var dorsal := F.ZERO
	var rate := F.ZERO
	var base: Array = run.base_q
	match run.mode:
		"hold": pass
		"target":
			if not F.valid(target.get("position_m")) or not F.valid(target.get("velocity_mps")):
				return {}
			nose = F.add(target.position_m, p, -1.0)
			var drift := F.add(target.velocity_mps, v, -1.0)
			if F.dot(nose, nose) > 0.0:
				rate = F.scale(F.cross(nose, drift), 1.0 / F.dot(nose, nose))
		"prograde", "retrograde":
			nose = F.scale(v, -1.0 if run.mode == "retrograde" else 1.0)
			dorsal = p
			if F.dot(v, v) > 0.0:
				rate = F.scale(F.cross(v, O.gravity(p, s.environment.mu)), 1.0 / F.dot(v, v))
		"radial", "inward":
			nose = F.scale(p, -1.0 if run.mode == "inward" else 1.0)
			dorsal = F.scale(v, -1.0)
			rate = F.scale(F.cross(p, v), 1.0 / F.dot(p, p))
		"normal", "antinormal":
			nose = F.cross(p, v)
			rate = F.scale(nose, 1.0 / F.dot(p, p))
			dorsal = p
			if run.mode == "antinormal":
				nose = F.scale(nose, -1.0)
		_: return {}
	if run.mode != "hold":
		if F.norm(nose) == 0.0 or not F.valid(rate):
			return {}
		base = _face(base, nose, dorsal)
	var pose := F.spin(base, Y, deg_to_rad(fmod(run.roll_deg, 360.0)))
	return {"base_q": base, "goal_q": pose, "rate": rate}


static func error(s: Dictionary, goal_pose: Dictionary, roll_lock: bool) -> Dictionary:
	var back := F.conjugate(s.attitude_q)
	var face: Array = goal_pose.goal_q
	var swing := _swing(F.rotate(back, F.rotate(face, Y)))
	var turn := swing
	if roll_lock:
		# Vector and scalar parts of q_body^-1 q_goal. q and -q are
		# equivalent, so use the hemisphere representing the short turn.
		var axis := F.add(F.scale(face, back[3]), back, face[3])
		axis = F.add(axis, F.cross(back, face))
		var w: float = back[3] * face[3] - F.dot(back, face)
		var sine := F.norm(axis)
		var sign_q := -1.0 if w < 0.0 else 1.0
		turn = F.scale(axis, sign_q * 2.0 * atan2(sine, absf(w)) / sine) if sine else F.ZERO
	var rates := F.add(F.rotate(back, goal_pose.rate), s.angular_rps, -1.0)
	if not roll_lock:
		rates[1] = 0.0
	return {"turn": turn, "pointing": F.norm(swing), "rates": rates}
