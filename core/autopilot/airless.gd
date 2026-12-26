extends RefCounted
## Powered surface departure, unpowered transfer and finite insertion.
## No authority over staging, propellant supply or the physical trajectory.
const Guide = preload("res://core/autopilot/guidance.gd")
const Pilot = preload("res://core/maneuvers/pilot.gd")
const Craft = Pilot.Craft
const Drive = Pilot.Drive
const F = Craft.F
const PHASES := ["departure", "climb", "transfer", "orient", "match"]
# Vertical-rate damping time during the pitch-over, in seconds.
const SETTLE_S := 2.5


static func accepts(s: Dictionary) -> bool:
	var env: Dictionary = s.environment
	return env.surface and env.density_kg_m3 == 0.0 and env.pressure_pa == 0.0 and env.mu > 0.0


static func issue(d: Dictionary) -> String:
	if d.thrust_n <= 0.0 or d.flow_kg_s <= 0.0:
		return "Activate a fueled engine stage before departure."
	if d.solid:
		return "Airless insertion needs an active stage that can cut and restart."
	return ""


static func _duration(s: Dictionary, d: Dictionary, speed: float) -> float:
	return Drive.cost(s.mass_kg, speed, d.exhaust_mps) / d.flow_kg_s


# Invert the average throttle over this physical interval, accounting for
# residual flow. A cutoff discards any larger closing-valve impulse.
static func _meter(ship: Craft, d: Dictionary, seconds: float, dt: float) -> void:
	var tau: float = d.spool_s
	var memory := tau * (1.0-exp(-dt/tau))/dt if tau > 0.0 else 0.0
	var old: float = ship.state.thrust_n/d.gross_n * memory
	var fraction := minf(1.0, seconds/dt)
	if old > fraction:
		ship.command("cut")
		old = 0.0
	Drive.set_input(ship, "throttle", clampf((fraction-old)/(1.0-memory), 0.0, 1.0))


static func _axes(ship: Craft, command: Array) -> void:
	var input := F.scale(command, 1.0/maxf(1.0, F.norm(command)))
	Drive.set_input(ship, "pitch", input[0])
	Drive.set_input(ship, "roll", input[1])
	Drive.set_input(ship, "yaw", -input[2])


static func _transfer(ship: Craft, d: Dictionary) -> Dictionary:
	Drive.neutral(ship)
	var path := Pilot.Coast.new()
	var s := ship.state
	if not path.read(s) or not path.events.has("AP"):
		return {"stop": "No reachable apoapsis • manual control"}
	var peak: Dictionary = path.events.AP
	var need: float = sqrt(s.environment.mu/F.norm(peak.position_m)) - peak.speed_mps
	var duration := _duration(s, d, need)
	var lead: float = 0.5*duration + d.spool_s
	return {"phase": "transfer", "ticks": maxi(1, floori((peak.time_s-lead)*s.hz))}


static func _ascent(ship: Craft, d: Dictionary, f: Dictionary, perf: Dictionary, ticks: int) -> Dictionary:
	var s := ship.state
	# Vis-viva at the lower end of an ellipse tangent to the target
	# circle. Re-evaluate the launch radius as the ship climbs.
	var speed := sqrt((2.0*f.mu/f.r) * (f.rt/(f.r+f.rt)))
	var need: float = speed - f.v
	if need <= Pilot.ACCURACY_MPS:
		return _transfer(ship, d)
	if need < 2.0*perf.accel*ticks/s.hz:
		ticks = 1
	var dt: float = ticks/float(s.hz)
	# Cancel cross-plane motion as well as turning toward the selected
	# course. The radial feedback damps the initial upward impulse.
	var current := F.add(s.velocity_mps, f.up, -f.u)
	var tangent := Pilot.G.unit(F.add(F.scale(f.east, speed), current, -1.0))
	var radial := clampf((f.g - f.u/SETTLE_S)/perf.accel, -1.0, 1.0)
	var aim := F.add(F.scale(f.up, radial), tangent, sqrt(1.0-radial*radial))
	var stick := Guide.steer(s, aim, perf)
	Drive.set_input(ship, "pitch", stick.pitch)
	Drive.set_input(ship, "yaw", stick.yaw)
	_meter(ship, d, _duration(s, d, need), dt)
	return {"phase": "climb", "ticks": ticks}


static func _insert(ship: Craft, d: Dictionary, f: Dictionary, phase: String, ticks: int) -> Dictionary:
	var s := ship.state
	# Unlike a fixed inertial maneuver, the requested circular velocity
	# moves with the vehicle. Measure it again at every control boundary.
	var left := F.add(F.scale(f.east, f.circular), s.velocity_mps, -1.0)
	var speed := F.norm(left)
	if speed <= Pilot.ACCURACY_MPS:
		return {"stop": "" if s.phase == "orbit" else "Insertion ended below orbit"}
	var t := _duration(s, d, speed)
	var dt: float = ticks/float(s.hz)
	var demand := Pilot.steering(s, d, left, dt)
	if t < 2.0*dt:
		ticks = 1
		dt = 1.0/s.hz
	# A final pulse inside nozzle travel can aim directly at the
	# residual. Bound even full torque through the entire pulse.
	var inertia := minf(s.inertia_kg_m2[0], s.inertia_kg_m2[2])
	var drift: float = demand.rate*t + 0.5*d.gimbal_nm*t*t/inertia
	if demand.angle + drift < d.gimbal_rad:
		var local := F.rotate(F.conjugate(s.attitude_q), Pilot.G.unit(left))
		var axis := Pilot.G.unit(F.cross(d.direction, local))
		_meter(ship, d, t, dt)
		_axes(ship, F.scale(axis, -demand.angle/d.gimbal_rad))
		return {"phase": "match", "ticks": ticks}
	# A local circular reference turns at n. Allow one second of
	# natural rotation while the controller settles, then track the
	# moving objective under power instead of chasing a stationary aim.
	var rate: float = f.circular/f.r
	var horizon: float = t + d.spool_s
	if phase == "match" or demand.angle + demand.rate*horizon < rate*(horizon+1.0):
		_meter(ship, d, t, dt)
		var authority: float = d.gimbal_nm + d.wheel_nm
		_axes(ship, F.scale(demand.torque, 1.0/authority) if authority > 0.0 else F.ZERO)
		return {"phase": "match", "ticks": ticks}
	return {"phase": "orient", "ticks": Pilot.fire(ship, d, left, ticks)}


static func update(ship: Craft, program: Dictionary) -> Dictionary:
	var s := ship.state
	if not accepts(s):
		return {"stop": "Left the airless flight frame • manual control"}
	var d := Drive.read(ship)
	var reason := issue(d)
	if reason:
		return {"stop": reason}
	if program.phase == "departure":
		ship.command("release")
		Drive.neutral(ship)
		Drive.set_input(ship, "throttle", 1.0)
		return {"phase": "climb", "ticks": maxi(1, roundi(s.hz/10.0))}
	var ticks := Pilot.ticks(s.hz)
	if program.phase == "climb" and s.contact_count:
		return {"phase": "climb", "ticks": ticks}
	var perf := {"force": d.thrust_n, "flow": d.flow_kg_s, "accel": d.thrust_n/s.mass_kg,
		"torque": d.wheel_nm + d.gimbal_nm*s.thrust_n/d.gross_n}
	var frame := Guide.flight(s, program.target_m, program.normal, perf)
	if program.phase == "climb":
		return _ascent(ship, d, frame, perf, ticks)
	return _insert(ship, d, frame, program.phase, ticks)
