extends RefCounted
## A single controller advances both vehicles while they share an approach.
## Positive pilot axial commands close toward the selected port face.
const Vehicle = preload("res://core/flight/vehicle.gd")
const Frame = preload("res://core/proximity/frame.gd")
const Port = preload("res://core/proximity/port.gd")
const Thrusters = preload("res://core/proximity/thrusters.gd")
const HZ := Vehicle.HZ
const DT := Vehicle.DT
const VERSION := "proximity/1"
const MODES := ["coast", "guide", "brake", "rcs", "abort", "capture", "locked"]
const INITIAL := {
	"mode": "coast", "side": 1.0, "axis_error_deg": 0.0, "angular_rate_deg_s": 0.0,
	"dwell_ticks": 0, "inward_mps2": 0.0, "radial_mps2": 0.0, "fuel_kg": 0.0,
	"missed": false, "inhibited": false, "dissipated_j": 0.0, "locked_z": 0.0, "locked_y": 0.0,
}

var active := false
var state := {}
var reason := ""
var _fixture := {}
var _run := {}
var _poses := []


static func station(altitude_m := 200000.0, angle_rad := 0.75, mass_kg := 100000.0):
	var body := Vehicle.new()
	if not is_finite(altitude_m) or altitude_m <= 0 or not is_finite(angle_rad):
		return null
	if not body.configure({"payload_kg": mass_kg, "target_altitude_m": altitude_m, "stages": []}):
		return null
	body.state.altitude_m = altitude_m
	body.state.max_altitude_m = altitude_m
	body.state.angle_rad = angle_rad
	body.state.horizontal_mps = sqrt(Vehicle.MU / (Vehicle.RADIUS + altitude_m))
	body.command("coast")
	return body


func _reject(message: String) -> bool:
	reason = message
	return false


static func _pose(ship) -> Array:
	var s: Dictionary = ship.state
	return [s.tick, s.partial_tick, s.angle_rad, s.altitude_m, s.horizontal_mps, s.vertical_mps]


func _measure(a, b) -> Dictionary:
	if _run.mode == "locked":
		return Frame.locked_pose(_run)
	return Frame.measure(a, b, _run.side, _fixture.reach_m)


func _readouts(a, b) -> void:
	var q := _measure(a, b)
	state = _run.duplicate()
	state.merge(q)
	state.guided = _run.mode == "guide"
	state.locked = _run.mode == "locked"
	state.dwell_s = _run.dwell_ticks * DT
	state.rcs_mps2 = Port.capacity(a, _fixture)
	state.stop_m = pow(maxf(q.closing_mps, 0.0), 2) / (2.0 * state.rcs_mps2) if state.rcs_mps2 > 0 else -1.0
	state.contact_reason = "" if state.locked else Port.reason(q, _run, _fixture)
	state.advisory = Port.advisory(state)
	_poses = [_pose(a), _pose(b)]


func begin(chaser, target, guided := true, fixture: Dictionary = {}) -> bool:
	if active:
		return _reject("End the current approach before changing ports.")
	if chaser == null or target == null or chaser == target or chaser.state.is_empty() or target.state.is_empty():
		return _reject("Select a chaser and a different target.")
	if chaser.state.altitude_m <= 0 or target.state.altitude_m <= 0:
		return _reject("A surface contact is outside the orbital approach model.")
	if target.state.thrust_n > 0 or target.state.guided:
		return _reject("The target is under power. Replan during coast.")
	var f := Port.fixture(fixture)
	if f.is_empty():
		return _reject("The port fixture needs finite physical measurements.")
	var relative := Frame.Geometry.relative(chaser, target)
	var side := 1.0 if relative.tangential_m >= 0.0 else -1.0
	_fixture = f
	_run = INITIAL.duplicate()
	_run.mode = "guide" if guided else "coast"
	_run.side = side
	_run.missed = absf(relative.tangential_m) <= f.reach_m
	chaser.command("coast")
	active = true
	reason = ""
	_readouts(chaser, target)
	return true


func _end(chaser) -> void:
	chaser.command("coast")
	active = false
	state = {}
	_fixture = {}
	_run = {}
	_poses = []


func command(chaser, target, id: String, value := 0.0, lateral := 0.0) -> bool:
	if not active or not is_finite(value) or not is_finite(lateral):
		return _reject("An active pair and finite controls are required.")
	if _run.mode == "locked" and id != "undock":
		return _reject("Release the locked port before changing flight control.")
	if id == "undock" and _run.mode != "locked":
		return _reject("No locked joint to release.")
	if _run.mode == "capture" and id not in ["abort", "cancel"]:
		return _reject("Abort soft capture before applying thrust.")
	reason = ""
	var mode := id
	var az := 0.0
	var ay := 0.0
	match id:
		"cancel":
			_end(chaser)
			return true
		"undock":
			Frame.release(chaser, target, _run.side, _fixture.release_mps)
			_run.inhibited = true
			_run.dwell_ticks = 0
			target._readouts()
			mode = "coast"
		"abort":
			_run.inhibited = true
			_run.dwell_ticks = 0
			az = -_fixture.rcs_mps2
		"guide":
			_run.axis_error_deg = 0.0
			_run.angular_rate_deg_s = 0.0
		"brake", "coast":
			pass
		"axis", "rate":
			if id == "axis":
				_run.axis_error_deg = wrapf(value, -180.0, 180.0)
			else:
				_run.angular_rate_deg_s = value
			_readouts(chaser, target)
			return true
		"in", "out", "up", "down", "rcs":
			mode = "rcs"
			if id in ["in", "out"]:
				az = _fixture.rcs_mps2 if id == "in" else -_fixture.rcs_mps2
			elif id in ["up", "down"]:
				ay = _fixture.rcs_mps2 if id == "up" else -_fixture.rcs_mps2
			else:
				az = value
				ay = lateral
		_:
			return _reject("Unknown proximity control.")
	_run.mode = mode
	_run.inward_mps2 = az
	_run.radial_mps2 = ay
	chaser.command("coast")
	_readouts(chaser, target)
	return true


func cancel(chaser, target) -> bool:
	return command(chaser, target, "cancel")


static func _emit(observer: Callable, event: String, a) -> void:
	if observer.is_valid():
		observer.call(event, a.state.tick * DT)


func _lock(q: Dictionary, a, observer: Callable) -> void:
	_run.locked_z = q.axial_m
	_run.locked_y = q.lateral_m
	_run.mode = "locked"
	_emit(observer, "Locked", a)


func _free_step(a, b, q: Dictionary, left: int, observer: Callable) -> Dictionary:
	if q.is_empty():
		q = _measure(a, b)
	Thrusters.fire(a, b, q, _run, _fixture)
	var ticks := 1
	if a.state.throttle <= 0:
		ticks = Thrusters.quiet_ticks(a, b, left, _fixture)
	if ticks > 1:
		a.advance(ticks * DT)
		b.advance(ticks * DT)
	else:
		var fuel: float = a.state.stage_fuel_kg
		Thrusters.integrate(a)
		Thrusters.integrate(b)
		_run.fuel_kg += fuel - a.state.stage_fuel_kg
		if fuel > 0 and a.state.stage_fuel_kg <= 0:
			a.state.throttle = 0.0
			_emit(observer, "Propellant exhausted", a)
	_run.axis_error_deg = wrapf(_run.axis_error_deg + ticks * DT * _run.angular_rate_deg_s, -180.0, 180.0)
	q = _measure(a, b)
	if q.axial_m <= 0 and not _run.missed:
		_run.missed = true
		_emit(observer, "Missed", a)
	elif q.axial_m > _fixture.range_m and _run.mode != "abort" and (_run.missed or _run.inhibited):
		_run.missed = false
		_run.inhibited = false
		_emit(observer, "Clear", a)
	if Port.reason(q, _run, _fixture).is_empty():
		a.state.throttle = 0.0
		_run.mode = "capture"
		_emit(observer, "Soft capture", a)
		if _fixture.dwell_s == 0:
			# A rigid coupler absorbs the relative motion at this same
			# epoch. Its impulses preserve centre-of-mass velocity.
			var reduced: float = a.state.mass_kg * b.state.mass_kg / (a.state.mass_kg + b.state.mass_kg)
			_run.dissipated_j += 0.5 * reduced * q.relative_mps * q.relative_mps
			_run.angular_rate_deg_s = 0.0
			Frame.joint(a, b, _run.side * (q.axial_m + _fixture.reach_m), q.lateral_m, 0, 0, 0)
			_lock(q, a, observer)
	return q


func _soft_tick(a, b, observer: Callable) -> void:
	var q := _measure(a, b)
	var required := ceili(_fixture.dwell_s * HZ)
	var left: int = required - _run.dwell_ticks
	var scale := float(left - 1) / left
	# Linearly reduce relative velocity over the remaining joint stroke.
	var mean_time := 0.5 * (1.0 + scale) * DT
	var z: float = q.axial_m + q.axial_mps * mean_time
	var y: float = q.lateral_m + q.lateral_mps * mean_time
	var reduced_mass: float = a.state.mass_kg * b.state.mass_kg / (a.state.mass_kg + b.state.mass_kg)
	_run.dissipated_j += 0.5 * reduced_mass * (1.0 - scale * scale) * q.relative_mps * q.relative_mps
	_run.axis_error_deg += _run.angular_rate_deg_s * mean_time
	_run.angular_rate_deg_s *= scale
	Frame.joint(a, b, _run.side * (z + _fixture.reach_m), y,
		_run.side * q.axial_mps * scale, q.lateral_mps * scale, 1)
	_run.dwell_ticks += 1
	q = _measure(a, b)
	if left == 1:
		# The analytical joint ended exactly at rest. Ignore projection
		# roundoff when classifying the direction of zero relative motion.
		q.closing_mps = 0.0
		q.relative_mps = 0.0
	if q.axial_m <= 0.0 or not Port.reason(q, _run, _fixture).is_empty():
		_run.dwell_ticks = 0
		_run.mode = "coast"
		_run.inhibited = true
		_emit(observer, "Capture lost", a)
	elif left == 1:
		_lock(q, a, observer)


func advance(chaser, target, seconds: float, on_event: Callable = Callable()) -> void:
	if not active or seconds <= 0.0 or not is_finite(seconds):
		return
	var a: Dictionary = chaser.state
	var b: Dictionary = target.state
	# Sample the interaction on one grid even if the two launch clocks
	# started at different fractions of a tick. Preserve each clock's credit.
	var pending: float = a.partial_tick + seconds * HZ
	var other: float = b.partial_tick + seconds * HZ
	var ticks := floori(pending + maxf(1e-10, 4e-16 * pending))
	var other_ticks := floori(other + maxf(1e-10, 4e-16 * other))
	var end: int = a.tick + ticks
	var target_end: int = b.tick + other_ticks
	if not is_finite(pending) or not is_finite(other) or end < a.tick or target_end < b.tick:
		reason = "Time jump exceeds the numerical clock."
		return
	var measured := {}
	a.partial_tick = 0.0
	b.partial_tick = 0.0
	while a.tick < end:
		if _run.mode == "locked":
			Frame.joint(chaser, target, _run.side * (_run.locked_z + _fixture.reach_m),
				_run.locked_y, 0.0, 0.0, end - a.tick)
		elif _run.mode == "capture":
			_soft_tick(chaser, target, on_event)
			measured = {}
		else:
			measured = _free_step(chaser, target, measured, end - a.tick, on_event)
		if a.phase in Vehicle.TERMINAL or b.phase in Vehicle.TERMINAL:
			_end(chaser)
			target._readouts()
			chaser.advance((end - a.tick + maxf(0.0, pending - ticks)) / HZ)
			target.advance((target_end - b.tick + maxf(0.0, other - other_ticks)) / HZ)
			reason = "Surface contact interrupted the approach."
			return
	a.partial_tick = maxf(0.0, pending - ticks)
	b.partial_tick = maxf(0.0, other - other_ticks)
	b.tick = target_end
	# The attitude controller holds the port axis. Translation jets fire
	# independently of this display angle and reuse the stage's propellant.
	a.pitch_deg = wrapf(-90.0 * _run.side - rad_to_deg(a.angle_rad - b.angle_rad)
		+ _run.axis_error_deg, -180.0, 180.0)
	chaser._readouts()
	target._readouts()
	_readouts(chaser, target)


func snapshot() -> Dictionary:
	if not active:
		return {}
	return {"schema": VERSION, "fixture": _fixture.duplicate(), "run": _run.duplicate(),
		"poses": _poses.duplicate(true)}


func restore(data: Variant, chaser, target) -> bool:
	if not data is Dictionary or chaser == null or target == null or chaser == target:
		return _reject("Invalid saved pair.")
	if data.is_empty():
		active = false
		state = {}
		reason = ""
		return true
	if not data.get("schema") is String or data.schema != VERSION or not data.get("fixture") is Dictionary:
		return _reject("Unrecognized approach format.")
	var f := Port.fixture(data.fixture)
	if f.is_empty() or not data.get("run") is Dictionary or not data.get("poses") is Array:
		return _reject("Invalid saved fixture.")
	if chaser.state.is_empty() or target.state.is_empty() or target.state.guided or target.state.thrust_n > 0:
		return _reject("The saved target is unavailable or under power.")
	var run: Dictionary = data.run.duplicate()
	if run.size() != INITIAL.size() or not run.has_all(INITIAL.keys()):
		return _reject("Unexpected approach data.")
	if run.get("mode") not in MODES or not Port.finite(run.get("side")) or absf(run.side) != 1.0:
		return _reject("Invalid approach mode or port side.")
	if not run.get("missed") is bool or not run.get("inhibited") is bool:
		return _reject("Missing release status.")
	for key in ["axis_error_deg", "angular_rate_deg_s", "inward_mps2", "radial_mps2",
		"dwell_ticks", "fuel_kg", "dissipated_j", "locked_z", "locked_y"]:
		if not Port.finite(run.get(key)):
			return _reject("Invalid saved measurement.")
	if run.fuel_kg < 0 or run.fuel_kg > chaser.state.burned_kg + 1e-6 or run.dissipated_j < 0:
		return _reject("Invalid saved fuel or energy accounting.")
	if run.dwell_ticks < 0 or run.dwell_ticks != int(run.dwell_ticks):
		return _reject("Invalid saved approach counters.")
	run.dwell_ticks = int(run.dwell_ticks)
	var required := ceili(f.dwell_s * HZ)
	var poses := [_pose(chaser), _pose(target)]
	if data.poses.size() != poses.size():
		return _reject("Both saved port poses are required.")
	for i in poses.size():
		if not data.poses[i] is Array or data.poses[i].size() != poses[i].size():
			return _reject("Invalid saved port pose.")
		for j in poses[i].size():
			# JSON decodes even whole ticks as floats. A nested array
			# comparison in Godot treats equal ints and floats as distinct.
			var tolerance := 0.0 if j == 0 else maxf(1e-14, 4e-16 * absf(poses[i][j]))
			if not Port.finite(data.poses[i][j]) or absf(data.poses[i][j] - poses[i][j]) > tolerance:
				return _reject("Saved port poses differ from the fleet.")
	var q := Frame.measure(chaser, target, run.side, f.reach_m)
	if run.mode == "locked":
		var x: float = run.side * (run.locked_z + f.reach_m)
		if run.dwell_ticks != required or not Frame.joint_matches(chaser, target, x, run.locked_y):
			return _reject("The saved lock differs from the physical joint.")
		q = Frame.locked_pose(run)
	elif run.mode == "capture":
		if run.dwell_ticks >= required:
			return _reject("The saved capture has inconsistent dwell.")
	elif run.dwell_ticks != 0:
		return _reject("An open port cannot have a partial dwell.")
	if run.mode in ["capture", "locked"] and (chaser.state.throttle > 0 or q.axial_m <= 0 or not Port.reason(q, run, f).is_empty()):
		return _reject("Saved vessels are outside the engagement envelope.")
	_fixture = f
	_run = run
	active = true
	reason = ""
	_readouts(chaser, target)
	return true
