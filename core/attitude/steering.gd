extends RefCounted
## Discrete rate steering and bounded allocation to real actuators.
const F = preload("res://core/rigid/frame.gd")
const Authority = preload("res://core/rigid/steering_authority.gd")


static func _request(s: Dictionary, error: Dictionary, bank: Authority, dt: float) -> Array:
	var tensor: Array = s.inertia_kg_m2
	var accel := []
	var rate_gain := minf(6.0, 0.8 / dt)
	var heading_gain := minf(2.0, 0.3 / dt)
	for i in 3:
		var angle: float = error.turn[i]
		# Plan to brake on the available opposite side of the turn.
		# A wheel can also unload momentum accumulated during acceleration.
		var opposite: float = -bank.negative[i] if angle > 0.0 else bank.positive[i]
		var brake: float = maxf(opposite, bank.wheel_nm) / tensor[i]
		var speed := heading_gain * absf(angle)
		if brake > 0.0:
			speed = minf(speed, sqrt(2.0 * 0.68 * brake * absf(angle)))
		accel.append((signf(angle) * speed + error.rates[i]) * rate_gain)
	var angular: Array = s.angular_rps
	var momentum := F.add(F.apply(tensor, angular), s.wheel_nms)
	return F.add(F.apply(tensor, accel), F.cross(angular, momentum))


## Conjugate gradients on the three stick columns. Rank-deficient engines
## (no roll or one free axis) do not require an invertible response matrix.
static func _stick(columns: Array, requested: Array) -> Array:
	var turn := F.ZERO
	var gradient := []
	for col in columns:
		gradient.append(F.dot(col, requested))
	var axis := gradient.duplicate()
	var squared := F.dot(gradient, gradient)
	var precision := squared * 1e-24
	for i in 3:
		if squared <= precision:
			break
		var torque := F.ZERO
		for j in 3:
			torque = F.add(torque, columns[j], axis[j])
		var projection := F.dot(torque, torque)
		if projection <= 0.0:
			break
		var gain := squared / projection
		turn = F.add(turn, axis, gain)
		for j in 3:
			gradient[j] -= gain * F.dot(columns[j], torque)
		var norm_squared := F.dot(gradient, gradient)
		axis = F.add(gradient, axis, norm_squared / squared)
		squared = norm_squared
	return F.scale(turn, 1.0 / F.norm(turn)) if F.norm(turn) > 1.0 else turn


## Simultaneous projected least squares. Equal and opposite outlets get
## equal commands. Unbalanced layouts are permitted to translate, and pay
## the corresponding propellant cost in the solver.
static func _valves(jets: Array, residual: Array, drift: Array) -> Dictionary:
	var valves := {}
	var lever := 0.0
	for jet in jets:
		lever = maxf(lever, jet.arm_m)
	var weight := 0.01 * lever * lever
	var reaction := F.ZERO
	for iteration in 16:
		var gradients := []
		var effect := F.ZERO
		var force := F.ZERO
		var length := 0.0
		for jet in jets:
			var old: float = valves.get(jet.id, 0.0)
			var slope := F.dot(jet.moment, residual) - weight * F.dot(jet.force, drift)
			if (old == 0.0 and slope < 0.0) or (old == 1.0 and slope > 0.0):
				slope = 0.0
			gradients.append(slope)
			length += slope * slope
			effect = F.add(effect, jet.moment, slope)
			force = F.add(force, jet.force, slope)
		var den := F.dot(effect, effect) + weight * F.dot(force, force)
		if den <= 0.0:
			break
		var changed := 0.0
		for i in jets.size():
			var jet: Dictionary = jets[i]
			var old: float = valves.get(jet.id, 0.0)
			var setting := clampf(old + gradients[i] * length / den, 0.0, 1.0)
			var delta := setting - old
			if delta == 0.0:
				continue
			if setting == 0.0:
				valves.erase(jet.id)
			else:
				valves[jet.id] = setting
			reaction = F.add(reaction, jet.moment, delta)
			residual = F.add(residual, jet.moment, -delta)
			drift = F.add(drift, jet.force, delta)
			changed = maxf(changed, absf(delta))
		if changed <= 1e-10:
			break
	return {"valves": valves, "moment": reaction}


static func solve(s: Dictionary, error: Dictionary, bank: Authority, dt: float) -> Dictionary:
	var request := _request(s, error, bank, dt)
	var turn := _stick(bank.columns, F.add(request, bank.bias, -1.0))
	var applied := bank.applied(turn)
	var valves := {}
	var remaining := F.add(request, applied, -1.0)
	if bank.jets and F.norm(remaining) > 1e-12 * maxf(1.0, F.norm(request)):
		var allocation := _valves(bank.jets, remaining, bank.jet_force)
		applied = F.add(applied, allocation.moment)
		valves = allocation.valves
	var limited := F.norm(F.add(request, applied, -1.0)) > 1e-6 * maxf(1.0, F.norm(request))
	return {"request": request, "command": applied, "turn": turn, "valves": valves, "limited": limited}
