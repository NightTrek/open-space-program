extends RefCounted
## One fuel interval can end between two solver ticks. No engine borrows
## another region's contents or receives a full tick of unpaid thrust.
const Readings := preload("res://core/propellants/readings.gd")
const Feed := preload("res://core/propellants/feed.gd")
const F = preload("res://core/rigid/frame.gd")


static func demand(rows: Dictionary, controls: Dictionary, air: Dictionary, library) -> Dictionary:
	var groups := {}
	var separate := {}
	for a in rows.values():
		if not a.r.enabled:
			continue
		if a.r.fuel_kg > 0.0:
			if not groups.has(a.pool):
				groups[a.pool] = {"tanks": [], "motors": [], "stock": 0.0}
			groups[a.pool].tanks.append(a.r)
			groups[a.pool].stock += a.r.fuel_kg
		if a.d.engine.is_empty() or not a.r.lit:
			continue
		var setting: float = 1.0 if a.d.propellant == "solid" else controls.throttle
		if setting == 0.0 and a.r.spool == 0.0:
			continue
		var perf: Dictionary = library.performance(a.d, air.pressure, 1.0, air.mach, air.rho)
		if perf.flow_kg_s <= 0.0 or perf.thrust_n <= 0.0:
			continue
		var motor := {"a": a, "target": setting, "perf": perf}
		if a.d.engine.has("feeds"):
			if not separate.has(a.region):
				separate[a.region] = []
			separate[a.region].append(motor)
		else:
			if not groups.has(a.pool):
				groups[a.pool] = {"tanks": [], "motors": [], "stock": 0.0}
			groups[a.pool].motors.append(motor)
	for region in separate:
		Feed.couple(groups, region, separate[region])
	return groups


# Integral of the motor's first-order throttle response, in full-power seconds.
static func _effective(motor: Dictionary, dt: float) -> float:
	var tau: float = motor.a.d.engine.get("spool_s", 0.0)
	if tau <= 0.0:
		return motor.target * dt
	if dt < Feed.Mixtures.SERIES_RATIO * tau and motor.a.d.engine.has("feeds"):
		return Feed.Mixtures.short_integral(motor, dt, 0.0)
	return maxf(0.0, motor.target * dt + (motor.a.r.spool - motor.target) * tau * (1.0 - exp(-dt / tau)))


static func _use(group: Dictionary, dt: float) -> float:
	if group.has("requests"):
		return Feed.demand_kg(group, dt)
	var kg := 0.0
	for motor in group.motors:
		kg += motor.perf.flow_kg_s * _effective(motor, dt)
	return kg


static func _until_empty(source: Dictionary, dt: float) -> float:
	if _use(source, dt) <= source.stock:
		return dt
	var low := 0.0
	var high := dt
	while true:
		var mid := 0.5 * (low + high)
		if mid == high or mid == low:
			break
		if _use(source, mid) < source.stock:
			low = mid
		else:
			high = mid
	return high


static func duration(groups: Dictionary, dt: float) -> float:
	for group in groups.values():
		if group.stock == 0.0 or group.motors.is_empty():
			continue
		if group.has("lines"):
			for source in group.lines:
				dt = _until_empty(source, dt)
		else:
			dt = _until_empty(group, dt)
	return dt


static func _vector(motor: Dictionary, at: Vector3, axes: Vector3) -> Array:
	var a: Dictionary = motor.a
	var e: Dictionary = a.d.engine
	var direction: Vector3 = (a.b * e.direction).normalized()
	var r: Vector3 = a.p + a.b * e.point_m - at
	if e.gimbal_rad > 0.0 and r.length_squared() > 0.0:
		# Project the desired torque into the nozzle's transverse plane.
		var turn := axes.cross(r.normalized())
		turn -= direction * direction.dot(turn)
		var angle: float = e.gimbal_rad * minf(1.0, turn.length())
		direction = (direction * cos(angle) + turn.normalized() * sin(angle)).normalized()
	return [r, direction]


# Return average thrust over the interval. A zero duration is a read-only
# instantaneous inspection used by editor, flight instruments and restore.
static func fire(groups: Dictionary, mass: Dictionary, axes: Vector3, dt: float, trace := {}) -> Dictionary:
	var out := {"body": [0.0, 0.0, 0.0], "torque": [0.0, 0.0, 0.0],
		"thrust": 0.0, "flow": 0.0, "depleted": false, "used": 0.0, "starved": false}
	for g in groups.values():
		if g.motors.is_empty():
			continue
		if g.stock <= 0.0:
			out.starved = true
			if dt > 0.0:
				for motor in g.motors:
					motor.a.r.spool = 0.0
			continue
		var spent := 0.0
		if g.has("lines"):
			if dt > 0.0:
				Feed.draw(g.lines, dt, out)
		else:
			spent = minf(g.stock, _use(g, dt))
		for motor in g.motors:
			var a: Dictionary = motor.a
			var tau: float = a.d.engine.get("spool_s", 0.0)
			var factor: float = motor.target if tau <= 0.0 else a.r.spool
			var flow_factor := factor
			if dt > 0.0:
				factor = _effective(motor, dt) / dt
				flow_factor = factor
				var decay := exp(-dt / tau) if tau > 0.0 else 0.0
				a.r.spool = clampf(motor.target + (a.r.spool - motor.target) * decay, 0.0, 1.0)
			elif g.has("lines"):
				flow_factor = Feed.Mixtures.flow_factor(factor, a.d.engine.part_load_loss)
			var thrust: float = motor.perf.thrust_n * factor
			var pair := _vector(motor, mass.at, axes)
			var force := F.scale(F.array(pair[1]), thrust)
			var torque := F.cross(F.array(pair[0]), force)
			if not trace.is_empty():
				var sample: Dictionary = trace[a.r.id]
				var arm: Vector3 = a.b * a.d.engine.point_m
				sample.force += F.vector(force)
				sample.moment += arm.cross(F.vector(force))
			out.body = F.add(out.body, force)
			out.torque = F.add(out.torque, torque)
			out.thrust += thrust
			out.flow += motor.perf.flow_kg_s * flow_factor
		if dt > 0.0 and spent > 0.0:
			var left: float = maxf(0.0, g.stock - spent)
			for tank in g.tanks:
				tank.fuel_kg *= left / g.stock
			out.used += spent
			if left == 0.0:
				out.depleted = true
	if dt > 0.0:
		out.flow = out.used / dt
	return out
