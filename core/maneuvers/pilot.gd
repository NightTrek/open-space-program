extends RefCounted
## Feedback controller. The requested vector is resolved in the osculating
## local frame at the scheduled epoch, then held in the inertial frame.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const G = preload("res://core/maneuvers/geometry.gd")
const Drive = preload("res://core/maneuvers/drive.gd")
const Coast = preload("res://core/projection/coast.gd")
const ACCURACY_MPS := 0.00005
const PILOT_HZ := 20.0
const SETTLED_RAD := 0.0001
const TERMINAL_RPS := 0.0005


static func ticks(hz: int) -> int:
	return maxi(1, roundi(hz / PILOT_HZ))


static func _command(craft: Craft, stick: Array) -> void:
	var axes := F.scale(stick, 1.0 / maxf(1.0, F.norm(stick)))
	Drive.set_input(craft, "pitch", axes[0])
	Drive.set_input(craft, "roll", axes[1])
	Drive.set_input(craft, "yaw", -axes[2])


static func lead(s: Dictionary, d: Dictionary) -> float:
	if d.wheel_nm == 0.0 or d.wheel_capacity_nms == 0.0:
		return 0.0
	var inertia := maxf(s.inertia_kg_m2[0], s.inertia_kg_m2[2])
	# Worst-case half turn, with independent torque-limited acceleration,
	# momentum-limited travel, and exponential attitude-settling phases.
	return 2.0 * sqrt(PI * inertia / d.wheel_nm) + PI * inertia / d.wheel_capacity_nms + 14.0


static func future(s: Dictionary, node: Dictionary, seconds: float, reference = null) -> Array:
	if reference and seconds > 0.0:
		var local: Dictionary = reference.after(s, seconds)
		if local:
			return G.vector(G.axes(local.position_m, local.velocity_mps), node)
	var orbit := Coast.new()
	if seconds > 0.0 and orbit.read(s):
		var at := orbit.at(seconds)
		if at:
			return G.vector(G.axes(at.position_m, at.velocity_mps), node)
	return G.vector(G.axes(s.position_m, s.velocity_mps), node)


static func steering(s: Dictionary, d: Dictionary, left: Array, step: float) -> Dictionary:
	var desired := F.rotate(F.conjugate(s.attitude_q), G.unit(left))
	var axis := F.cross(d.direction, desired)
	var angle := atan2(F.norm(axis), F.dot(d.direction, desired))
	if F.norm(axis) == 0.0 and angle > 0.0:
		axis = G.axes(d.direction, F.ZERO).forward
	axis = G.unit(axis)
	var inertia: Array = s.inertia_kg_m2
	var moment := F.norm(F.apply(inertia, axis))
	var wheels: bool = d.wheel_nm > 0.0 and d.wheel_capacity_nms > 0.0
	var authority: float = d.wheel_nm if wheels else d.gimbal_nm
	var accel: float = authority / moment if moment > 0.0 else 0.0
	var gain := minf(5.0, 0.45 / step)
	var speed := minf(0.5 * gain * angle, sqrt(1.6 * accel * angle))
	if moment > 0.0 and not wheels and d.thrust_n > 0.0:
		# A gimbal-only turn has to buy angular impulse with propellant.
		# Spread that impulse over the arc when the requested burn is small.
		var turn_per_mps: float = d.gimbal_nm * s.mass_kg / (d.thrust_n * moment)
		speed = minf(speed, turn_per_mps * F.norm(left) * 0.08)
	var rates := F.add(F.scale(axis, speed), s.angular_rps, -1.0)
	var accel_demand := F.scale(rates, gain)
	var gyroscope := F.cross(s.angular_rps, F.add(F.apply(inertia, s.angular_rps), s.wheel_nms))
	var torque := F.add(F.apply(inertia, accel_demand), gyroscope)
	return {"torque": torque, "angle": angle, "wheels": wheels, "rate": F.norm(s.angular_rps)}


static func point(craft: Craft, d: Dictionary, left: Array, dt: float) -> void:
	var demand := steering(craft.state, d, left, dt)
	_command(craft, F.scale(demand.torque, 1.0 / d.wheel_nm))


# Invert the average spool response over the chosen controller interval.
# If a closing valve would still overshoot, use the actual cutoff actuator
# before asking for the metered final pulse.
static func _meter(craft: Craft, d: Dictionary, fraction: float, dt: float) -> float:
	var tau: float = d.spool_s
	var memory := tau * (1.0 - exp(-dt / tau)) / dt if tau > 0.0 else 0.0
	var old: float = craft.state.thrust_n / d.thrust_n * memory
	if old > fraction:
		craft.command("cut")
		old = 0.0
	var throttle := clampf((fraction - old) / (1.0 - memory), 0.0, 1.0)
	Drive.set_input(craft, "throttle", throttle)
	return old + throttle * (1.0 - memory)


static func _direct(s: Dictionary, d: Dictionary, left: Array, dt: float, time: float) -> Array:
	if d.gimbal_rad <= 0.0:
		return []
	# A final impulse within nozzle travel can point at the residual directly.
	# Bound the drift from both existing spin and the induced angular impulse.
	var predicted := F.spin(s.attitude_q, s.angular_rps, 0.5 * dt)
	var aim := F.rotate(F.conjugate(predicted), G.unit(left))
	var axis := F.cross(d.direction, aim)
	var angle := atan2(F.norm(axis), F.dot(d.direction, aim))
	var travel: float = time + d.spool_s
	var inertia := minf(s.inertia_kg_m2[0], s.inertia_kg_m2[2])
	var spin: float = time * d.gimbal_nm * angle / (d.gimbal_rad * inertia)
	var drift: float = (F.norm(s.angular_rps) + spin) * travel
	if angle + drift > d.gimbal_rad or (time > dt and spin + F.norm(s.angular_rps) > TERMINAL_RPS):
		return []
	return F.scale(G.unit(axis), -angle / d.gimbal_rad)


static func fire(craft: Craft, d: Dictionary, left: Array, interval: int) -> int:
	var s := craft.state
	var speed := F.norm(left)
	var time: float = Drive.cost(s.mass_kg, speed, d.exhaust_mps) / d.flow_kg_s
	if time < 2.0 * interval / s.hz:
		interval = 1
	var dt := interval / float(s.hz)
	var fraction := minf(1.0, time / dt)
	var direct := _direct(s, d, left, dt, time)
	if direct:
		_meter(craft, d, fraction, dt)
		_command(craft, direct)
		return interval
	var demand := steering(s, d, left, dt)
	if demand.angle + demand.rate * (time + d.spool_s) > SETTLED_RAD:
		if demand.wheels:
			fraction = 0.0
		elif d.gimbal_nm > 0.0:
			fraction = minf(fraction, F.norm(demand.torque) / d.gimbal_nm)
	var power := _meter(craft, d, fraction, dt)
	var authority: float = d.wheel_nm + d.gimbal_nm * power
	_command(craft, F.scale(demand.torque, 1.0 / authority) if authority > 0.0 else F.ZERO)
	return interval
