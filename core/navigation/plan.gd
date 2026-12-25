extends RefCounted
## A queue owns thrust only while pending. Commands point along the instantaneous
## local tangent and vertical in Vela's equatorial plane. All values are SI.

const Vehicle = preload("res://core/flight/vehicle.gd")
const VERSION := "maneuvers/1"
const HZ := Vehicle.HZ
var nodes: Array = []
var burns: Array = []
var reason := ""
var active := false
var duration_s := 0.0
var fuel_kg := 0.0
var delta_v_mps := 0.0

var _origin: Dictionary = {}
var _segments: Array = []
var _cursor := 0


static func _finite(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x)


static func clone_ship(ship):
	var copy := Vehicle.new()
	return copy if ship != null and copy.restore(ship.state) else null


func pending() -> bool:
	return _cursor < _segments.size()


func _until(ship, tick: int) -> float:
	return maxf(0.0, (tick - ship.state.tick - ship.state.partial_tick) / HZ)


func next_offset_s(ship) -> float:
	if not pending():
		return 0.0
	var segment: Dictionary = _segments[_cursor]
	return _until(ship, segment.end if active else segment.start)


func remaining_s(ship) -> float:
	return _until(ship, _segments[-1].end) if pending() else 0.0


func _reject(message: String) -> bool:
	reason = message
	return false


func _compile(ship, commands: Array) -> bool:
	var s: Dictionary = ship.state
	if s.phase in Vehicle.TERMINAL and not commands.is_empty():
		return _reject("Start a flight before planning an orbital burn.")
	_origin = s.duplicate(true)
	var stages: Array = s.design.stages
	var index: int = s.stage
	var mass: float = s.mass_kg
	var tank: float = s.stage_fuel_kg
	var end: int = s.tick
	for node in commands:
		if not node is Dictionary or not _finite(node.get("offset_s")) or node.offset_s < 0:
			return _reject("Each ignition needs a finite nonnegative delay.")
		if not _finite(node.get("tangential_mps")) or not _finite(node.get("radial_mps")):
			return _reject("Specify finite tangential and radial velocity changes.")
		var offset: float = s.partial_tick + float(node.offset_s) * HZ
		var delay := ceili(offset - maxf(1e-10, 4e-16 * offset))
		if not is_finite(offset) or delay < 0 or s.tick + delay < s.tick:
			return _reject("The ignition time is outside the numerical range.")
		var start: int = s.tick + delay
		if start < end:
			return _reject("Ignition times must be in order and burns cannot overlap.")
		var cost := sqrt(float(node.tangential_mps) ** 2 + float(node.radial_mps) ** 2)
		if not is_finite(cost):
			return _reject("Velocity change is outside the numerical range.")
		var left := cost
		var pitch := rad_to_deg(atan2(node.tangential_mps, node.radial_mps))
		var initial_fuel := fuel_kg
		end = start
		if cost == 0:
			_segments.append({"start": start, "end": start, "stage": index,
				"pitch": 0.0, "throttle": 0.0, "node": nodes.size()})
		while left > 0.0:
			if index >= stages.size():
				return _reject("Insufficient propellant for burn %d." % (nodes.size() + 1))
			var motor: Dictionary = ship.active_stage() if index == s.stage else stages[index]
			if tank <= 0:
				mass -= motor.dry_kg
				index += 1
				if index < stages.size():
					tank = stages[index].fuel_kg
				continue
			if motor.thrust_n <= 0 or motor.exhaust_mps <= 0:
				return _reject("The active stage cannot produce thrust.")
			# Rocket equation, followed by exact planning of complete physics
			# ticks. Lower the throttle slightly for the last fractional tick.
			var exhaust: float = motor.exhaust_mps
			var available := exhaust * log(mass / (mass - tank))
			var x := left / exhaust
			var fraction := x * (1.0 - 0.5 * x) if x < 1e-8 else 1.0 - exp(-x)
			var spent := tank if left >= available else minf(tank, mass * fraction)
			var time: float = spent * exhaust / motor.thrust_n
			var ticks := ceili(time * HZ)
			if not is_finite(time) or ticks <= 0:
				return _reject("The burn time is outside the numerical range.")
			var power := minf(1.0, time * HZ / ticks)
			if not is_finite(power) or power <= 0 or end + ticks < end:
				return _reject("The required burn is outside the numerical range.")
			_segments.append({"start": end, "end": end + ticks, "stage": index,
				"pitch": pitch, "throttle": power, "node": nodes.size()})
			end += ticks
			fuel_kg += spent
			tank -= spent
			mass -= spent
			left = maxf(0, left - available)
		delta_v_mps += cost
		nodes.append({"offset_s": node.offset_s, "tangential_mps": node.tangential_mps,
			"radial_mps": node.radial_mps})
		burns.append({"offset_s": _until(ship, start), "duration_s": float(end - start) / HZ,
			"delta_v_mps": cost, "fuel_kg": fuel_kg - initial_fuel, "stage": index,
			"pitch_deg": pitch, "cutoff_s": _until(ship, end)})
	duration_s = remaining_s(ship)
	return true


func _adopt(plan) -> void:
	nodes = plan.nodes
	burns = plan.burns
	duration_s = plan.duration_s
	fuel_kg = plan.fuel_kg
	delta_v_mps = plan.delta_v_mps
	_origin = plan._origin
	_segments = plan._segments
	_cursor = plan._cursor
	active = plan.active
	reason = ""


func set_plan(ship, commands: Array) -> bool:
	var candidate = get_script().new()
	if not candidate._compile(ship, commands):
		return _reject(candidate.reason)
	if pending() or candidate.pending():
		ship.command("coast")
	_adopt(candidate)
	return true


func cancel(ship) -> void:
	if active:
		ship.command("coast")
	_adopt(get_script().new())


func _emit(observer: Callable, event: String, ship) -> void:
	if observer.is_valid():
		observer.call(event, ship.state.elapsed_s)


# Address each boundary by its absolute physics tick. Repeated subtraction
# of a day-long coast from a short final burn can lose one entire tick.
static func _fly_to(ship, tick: int, fraction: float, observer: Callable) -> void:
	var gap: float = tick - ship.state.tick + (fraction - ship.state.partial_tick)
	if gap > 0.0:
		ship.advance(gap / HZ, observer)
		if ship.state.tick < tick and ship.state.phase not in Vehicle.TERMINAL:
			# Recover a whole tick rounded just below the seconds conversion.
			gap = tick - ship.state.tick + (fraction - ship.state.partial_tick)
			ship.advance(gap / HZ, observer)


static func _whole_ticks(pending_ticks: float) -> int:
	return floori(pending_ticks + maxf(1e-10, 4e-16 * pending_ticks))


func advance(ship, seconds: float, on_event: Callable = Callable()) -> void:
	if seconds <= 0 or not is_finite(seconds):
		return
	if not pending():
		ship.advance(seconds, on_event)
		return
	var pending_ticks: float = ship.state.partial_tick + seconds * HZ
	var whole := _whole_ticks(pending_ticks)
	_advance_to(ship, ship.state.tick + whole, maxf(0.0, pending_ticks - whole), on_event)


func _advance_to(ship, finish: int, fraction: float, on_event: Callable) -> void:
	while pending():
		var seg: Dictionary = _segments[_cursor]
		var boundary: int = seg.end if active else seg.start
		var reached := finish >= boundary
		_fly_to(ship, boundary if reached else finish, 0.0 if reached else fraction, on_event)
		if ship.state.phase in Vehicle.TERMINAL:
			cancel(ship)
			reason = "Contact interrupted the planned flight."
			return
		if not reached:
			return
		if active:
			ship.command("coast")
			_emit(on_event, "Cutoff", ship)
			_cursor += 1
			active = false
		elif seg.start == seg.end:
			_cursor += 1
			_emit(on_event, "Waypoint", ship)
		else:
			while ship.state.stage < seg.stage:
				if not ship.command("stage"):
					cancel(ship)
					reason = "The planned stage is unavailable."
					return
				_emit(on_event, "Separation", ship)
			if ship.state.stage != seg.stage or ship.state.stage_fuel_kg <= 0:
				cancel(ship)
				reason = "The active stage differs from the plan."
				return
			ship.command("pitch", seg.pitch)
			ship.command("throttle", seg.throttle)
			active = true
			_emit(on_event, "Ignition", ship)
	_fly_to(ship, finish, fraction, on_event)


func snapshot() -> Dictionary:
	if not pending():
		return {}
	return {"schema": VERSION, "origin": _origin.duplicate(true), "nodes": nodes.duplicate(true)}


func restore(data: Variant, ship) -> bool:
	if not data is Dictionary:
		return _reject("Invalid plan.")
	if data.is_empty():
		_adopt(get_script().new())
		return true
	if not data.get("schema") is String or data.schema != VERSION:
		return _reject("Unrecognized plan version.")
	if not data.get("origin") is Dictionary or not data.get("nodes") is Array:
		return _reject("A saved plan needs its starting state and commands.")
	var check := Vehicle.new()
	if not check.restore(data.origin) or check.state.design != ship.state.design:
		return _reject("The flight design has changed.")
	var candidate = get_script().new()
	if not candidate.set_plan(check, data.nodes):
		return _reject(candidate.reason)
	var elapsed: float = (ship.state.tick - check.state.tick + ship.state.partial_tick - check.state.partial_tick) / HZ
	if elapsed < 0 or elapsed > candidate.duration_s:
		return _reject("The queued flight time is inconsistent.")
	candidate.advance(check, elapsed)
	if not candidate.pending() or check.state.stage != ship.state.stage or check.state.tick != ship.state.tick:
		return _reject("The saved queue does not match the flight.")
	for key in ["mode", "phase", "parachute"]:
		if check.state[key] != ship.state[key]:
			return _reject("The flight controls differ from the saved plan.")
	for key in ["fuel_kg", "mass_kg", "altitude_m", "angle_rad", "vertical_mps",
			"horizontal_mps", "pitch_deg", "throttle"]:
		if absf(check.state[key] - ship.state[key]) > 1e-5:
			return _reject("Replay differs from the saved trajectory.")
	_adopt(candidate)
	return true
