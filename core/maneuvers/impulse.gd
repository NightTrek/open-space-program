extends RefCounted
## Record an interval at a controller boundary. Reaching that boundary in
## one jump or many partial frames must give the same inertial impulse.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const G = preload("res://core/maneuvers/geometry.gd")


static func anchor(s: Dictionary) -> Dictionary:
	return {"tick": s.tick, "p": s.position_m.duplicate(), "v": s.velocity_mps.duplicate(),
		"mass_kg": s.mass_kg, "burned_kg": s.burned_kg, "impulse_ns": s.impulse_ns,
		"center": s.com_m.duplicate(), "q": s.attitude_q.duplicate(), "w": s.angular_rps.duplicate()}


static func measure(delta: Array, spent: float, used: float, r: Dictionary) -> void:
	r.achieved = F.add(r.achieved, delta)
	# Motor axes are stored as float32 transforms. The sum of their
	# magnitudes must cover the resultant even at the last rounding bit.
	r.spent_mps += maxf(spent, F.norm(delta))
	r.used_kg += used


static func evaluate(r: Dictionary, s: Dictionary) -> void:
	# A legacy save can include an unfinished sample between control
	# boundaries. New saves already measure every propulsion substep.
	var a: Dictionary = r.reference
	if not a:
		return
	r.reference = {}
	var ns: float = s.impulse_ns - a.impulse_ns
	if ns <= 0.0:
		return
	var used: float = s.burned_kg - a.burned_kg
	var speed: float = ns / (s.mass_kg + 0.5 * used)
	if used > 1e-7 * a.mass_kg:
		speed = ns * log(a.mass_kg / s.mass_kg) / used
	var dt: float = (s.tick - a.tick) / float(s.hz)
	var change := F.add(s.velocity_mps, a.v, -1.0)
	var gravity := F.add(Craft.O.gravity(a.p, s.environment.mu), Craft.O.gravity(s.position_m, s.environment.mu))
	change = F.add(change, gravity, -0.5 * dt)
	# A migrating mass centre also changes its rotational velocity. Remove
	# that component before measuring the direction of propulsion.
	var delta := F.add(s.com_m, a.center, -1.0)
	var spin := F.add(s.angular_rps, a.w)
	var q := F.spin(a.q, spin, dt * 0.25)
	change = F.add(change, F.rotate(q, F.cross(spin, delta)), -0.5)
	r.achieved = F.add(r.achieved, G.unit(change), speed)
	r.spent_mps += speed
	r.used_kg += used


static func reading(r: Dictionary, node: Dictionary, s: Dictionary) -> Dictionary:
	var p := r.duplicate(true)
	evaluate(p, s)
	var target: Array = p.goal if p.goal else G.vector(G.axes(s.position_m, s.velocity_mps), node)
	var left := F.add(target, p.achieved, -1.0)
	var local := F.rotate(F.conjugate(s.attitude_q), left)
	var angle := atan2(sqrt(local[0] * local[0] + local[2] * local[2]), local[1])
	return {"id": node.id, "epoch_s": node.epoch_s, "started_s": p.started_s, "goal_mps": F.norm(target),
		"achieved_mps": F.norm(p.achieved), "left_mps": F.norm(left), "error_rad": angle,
		"used_kg": p.used_kg, "spent_mps": p.spent_mps, "delta_mps": p.achieved, "target_mps": target}
