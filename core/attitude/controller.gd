extends RefCounted
## An optional steering owner for one free-flight primary. Commands only
## change stick and valve demands. A range owns time, staging, target IDs
## and handover to other controllers.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const Aim = preload("res://core/attitude/aim.gd")
const Authority = preload("res://core/rigid/steering_authority.gd")
const Drive = preload("res://core/rigid/steering_drive.gd")
const Record = preload("res://core/attitude/record.gd")
const Steering = preload("res://core/attitude/steering.gd")
const Readings = preload("res://core/attitude/readings.gd")

var _run := {}
var reason := ""
var status := "Manual"
## Flight age at an automatic handover, before the remainder of a jump.
var released_s: float = -1.0
var mode: String:
	get: return _run.get("mode", "")
var target_id: int:
	get: return _run.get("target_id", 0)


func active() -> bool:
	return not _run.is_empty()


## Let the range check this pilot before sampling targets or moving a companion.
func matches_clock(craft: Craft) -> bool:
	return active() and craft != null and not craft.state.is_empty() \
		and _run.stamp.tick == craft.state.tick and _run.stamp.hz == craft.state.hz


func _reject(message: String) -> bool:
	reason = message
	return false


## Capture one common-time sample before any flights move. The callable
## closes over detached coordinates, not either live craft or its history.
static func tracker(chaser: Craft, receiver: Craft) -> Callable:
	if not chaser or not receiver or receiver == chaser or not chaser.state or not receiver.state:
		return Callable()
	var a := chaser.state
	var b := receiver.state
	var translated := {}
	if a.environment != b.environment:
		if not receiver.reference:
			return Callable()
		translated = receiver.reference.in_frame(b, a.environment)
		if not translated:
			return Callable()
	# Their launch epochs can differ by a fraction of a step. Compensate
	# only this measured skew, with a first-order velocity prediction.
	var delta: float = b.partial_tick / float(b.hz) - a.partial_tick / float(a.hz)
	if chaser.reference and receiver.reference:
		var first: float = chaser.reference.launch_epoch_s + a.elapsed_s
		var second: float = receiver.reference.launch_epoch_s + b.elapsed_s
		if absf(first - second) > 1e-10 + maxf(absf(first), absf(second)) * 1e-15:
			return Callable()
		delta = (chaser.reference.launch_epoch_s - receiver.reference.launch_epoch_s) \
			+ (a.tick / float(a.hz) - b.tick / float(b.hz))
	var velocity: Array = translated.get("velocity_mps", b.velocity_mps).duplicate()
	var position := F.add(translated.get("position_m", b.position_m), velocity, delta)
	var tick: int = a.tick
	return func(at: int) -> Dictionary:
		return {"position_m": position.duplicate(), "velocity_mps": velocity.duplicate()} if at == tick else {}


static func _target(craft: Craft, selected: Craft) -> Dictionary:
	var sample := tracker(craft, selected)
	return sample.call(craft.state.tick) if sample.is_valid() else {}


static func _bank(craft: Craft, jets: bool) -> Authority:
	return Authority.new(craft, jets, Record.stride(craft.state) / float(craft.state.hz))


func engage(craft: Craft, heading: String, options := {}, target: Craft = null) -> bool:
	if not craft or craft.state.is_empty():
		return _reject("Choose a prepared vehicle.")
	var candidate := Record.create(craft.state, heading, options)
	if not candidate:
		return _reject("Check the heading, target identifier, roll and steering options.")
	var sample := _target(craft, target) if heading == "target" else {}
	var goal := Aim.goal(craft.state, candidate, sample)
	if not goal:
		return _reject(Readings.undefined(heading))
	candidate.base_q = goal.base_q
	candidate.signature = _bank(craft, candidate.jets).signature
	_run = candidate
	reason = ""
	status = "Armed"
	released_s = -1.0
	return true


func cancel(craft: Craft) -> void:
	if active() and craft and craft.state:
		Drive.release(craft)
	_run = {}
	status = "Manual"
	released_s = -1.0
	reason = ""


func manual(craft: Craft, axis: String, value: float) -> bool:
	if not craft or not craft.state or axis not in ["pitch", "roll", "yaw", "damping"]:
		return _reject("Choose an available manual steering control.")
	if not is_finite(value) or absf(value) > 1.0 or (axis == "damping" and value < 0.0):
		return _reject("Choose a normalized steering command.")
	cancel(craft)
	return craft.command(axis, value)


func _monitor(bank: Authority) -> void:
	if bank.signature != _run.signature:
		_run.changed = true
		_run.signature = bank.signature


## Call after throttle changes or separation. Stage separation can reduce
## the surviving body's cumulative fuel meter, so close the old interval.
func refresh(craft: Craft) -> bool:
	if not active():
		return true
	if not matches_clock(craft):
		return _reject("Refresh the active vehicle at its recorded solver tick.")
	var bank := _bank(craft, _run.jets)
	if bank.gimbal_nm > 0.0 and craft.state.controls.throttle != _run.stamp.controls[4]:
		_run.changed = true
	_run.past_kg += _run.stamp.spent - _run.anchor_kg
	_run.anchor_kg = craft.state.burned_kg
	_run.next_tick = craft.state.tick
	_run.valves = {}
	_monitor(bank)
	_run.stamp = Record.stamp(craft.state)
	reason = ""
	return true


func due(craft: Craft) -> bool:
	return active() and craft != null and not craft.state.is_empty() and _run.next_tick == craft.state.tick


func _next_tick(craft: Craft) -> int:
	var tick: int = _run.next_tick
	if due(craft):
		tick += mini(Record.stride(craft.state), 0x7fffffffffffffff - tick)
	return tick


# All clock readings passed here are positive binary64 values.
static func _adjacent(value: float, step: int) -> float:
	var bits := PackedByteArray()
	bits.resize(8)
	bits.encode_double(0, value)
	bits.encode_s64(0, bits.decode_s64(0) + step)
	return bits.decode_double(0)


# Work on the range clock. A rounded sum and its immediate successor
# can both subtract back to the very same unsolved age.
static func _range_time(epoch: float, tick: int, hz: int) -> float:
	var at := epoch + tick / float(hz)
	while (at - epoch) * hz < tick:
		at = _adjacent(at, 1)
	# A large solved age can round ahead by an entire tick. If so, the
	# same receiver pose can be available at several earlier instants.
	if Craft.absolute_tick((at - epoch) * hz) > tick:
		var prior := _adjacent(at, -1)
		while prior >= epoch and Craft.absolute_tick((prior - epoch) * hz) >= tick:
			at = prior
			prior = _adjacent(at, -1)
	return at


## Return a flight AGE for callers that add the launch epoch themselves.
func next_sample_s(craft: Craft) -> float:
	if mode != "target" or not craft or not craft.state:
		return INF
	var tick := _next_tick(craft)
	var hz: int = craft.state.hz
	var epoch := craft.launch_epoch_s()
	var at := _range_time(epoch, tick, hz)
	var age := tick / float(hz)
	if epoch + age != at:
		# The earliest range instant may have no matching flight age.
		age = at - epoch
		if epoch + age < at:
			age = _adjacent(age, 1)
	return age


## Return the next sample on the range clock, clipped to the requested stop.
## On coarse clocks check the whole request before the first craft moves.
func sample_limit_s(craft: Craft, epoch: float, finish: float, preflight: bool) -> float:
	var tick := _next_tick(craft)
	var hz: int = craft.state.hz
	var first := _range_time(epoch, tick, hz)
	if first > finish:
		return finish
	if preflight and (_adjacent(finish, 1) - finish) * hz > 0.25:
		var end := Craft.absolute_tick((finish - epoch) * hz)
		if end < tick:
			return epoch
		# Start at the last required sample. Earlier clocks have at least
		# as much precision. With four range steps per tick even rounding
		# the age, the range time and its inverse cannot skip a sample.
		var stride := Record.stride(craft.state)
		var sample := end - (end - tick) % stride
		while sample >= tick:
			var at := _range_time(epoch, sample, hz)
			if at > finish or Craft.absolute_tick((at - epoch) * hz) != sample:
				return epoch # Trigger the no-progress guard before any slice.
			if (_adjacent(at, 1) - at) * hz <= 0.25:
				break
			sample -= stride
	return first


func _sample(craft: Craft, target: Callable) -> bool:
	var s := craft.state
	var point: Variant = target.call(s.tick) if mode == "target" and target.is_valid() else {}
	var goal := Aim.goal(s, _run, point if point is Dictionary else {})
	if not goal:
		var message := Readings.undefined(mode)
		cancel(craft)
		status = "Released"
		# A new command can arrive between ticks. Record the age at
		# this sample so a lost target cannot predate the command.
		released_s = s.elapsed_s
		return _reject(message)
	_run.base_q = goal.base_q
	var bank := _bank(craft, _run.jets)
	_monitor(bank)
	var error := Aim.error(s, goal, _run.roll_lock)
	var stride := Record.stride(s)
	var input := Steering.solve(s, error, bank, stride / float(s.hz))
	Drive.steer(craft, input.turn)
	_run.valves = input.valves
	_run.next_tick = s.tick + mini(stride, 0x7fffffffffffffff - s.tick)
	status = Readings.label(s, bank, error, input)
	return true


func advance(craft: Craft, seconds: float, observer := Callable(), target := Callable()) -> bool:
	if not craft or not craft.state or not is_finite(seconds) or seconds < 0.0:
		return _reject("Choose a vehicle and a finite nonnegative duration.")
	if not active():
		return craft.advance(seconds, observer)
	var s := craft.state
	if not matches_clock(craft):
		return _reject("Only one controller may advance the vehicle clock.")
	if seconds == 0.0:
		_run.stamp.phase = s.partial_tick
		return true
	var pending: float = seconds * s.hz
	if not is_finite(pending) or pending >= 9223372036854775808.0:
		return _reject("The interval exceeds the integer tick representation.")
	var whole := floori(pending)
	var phase: float = pending - whole + s.partial_tick
	if phase >= 1.0 or 1.0 - phase <= 1e-10:
		whole += 1
		phase = maxf(0.0, phase - 1.0)
	if whole > 0x7fffffffffffffff - s.tick:
		return _reject("The resulting epoch exceeds the integer tick representation.")
	var finish: int = s.tick + whole
	return _integrate(craft, finish, phase, observer, target)


func advance_to_tick(craft: Craft, finish: int, phase: float, observer := Callable(), target := Callable()) -> bool:
	if not craft or not craft.can_advance_to_tick(finish, phase):
		return _reject("Choose a valid forward flight tick.")
	reason = ""
	if not active():
		return craft.advance_to_tick(finish, phase, observer)
	var s := craft.state
	if not matches_clock(craft):
		return _reject("Only one controller may advance the vehicle clock.")
	if finish == s.tick and phase == s.partial_tick:
		return advance(craft, 0.0, observer, target)
	return _integrate(craft, finish, phase, observer, target)


func _integrate(craft: Craft, finish: int, phase: float, observer: Callable, target: Callable) -> bool:
	var s := craft.state
	var drive := Drive.new(craft)
	reason = ""
	# Consume the initial sample even when this display frame advances
	# only a fractional tick. Never defer it to a later receiver position.
	while true:
		if due(craft) and not _sample(craft, target):
			return craft.advance_to_tick(finish, phase, observer)
		var until := mini(_run.next_tick, finish)
		if not drive.integrate(craft, _run.jets, _run.valves, until, phase if until == finish else 0.0, observer):
			return _reject(drive.reason)
		if until == finish:
			break
	_run.stamp = Record.stamp(s)
	return true


func view(craft: Craft, target: Craft = null) -> Dictionary:
	var sample := _target(craft, target) if mode == "target" else {}
	return Readings.view(craft, _run, sample, status, reason)


func snapshot() -> Dictionary:
	return _run.duplicate(true)


func restore(data: Variant, craft: Craft) -> bool:
	if not data is Dictionary or not craft or not craft.state or (data and not Record.valid(data, craft)):
		return _reject("Check the saved steering owner, body state, clock and installed hardware.")
	_run = data.duplicate(true)
	released_s = -1.0
	reason = ""
	status = "Armed" if active() else "Manual"
	if active():
		_run.next_tick = int(_run.next_tick)
		_run.start_tick = int(_run.start_tick)
		_run.target_id = int(_run.target_id)
		if _run.jets:
			Drive.new(craft).refresh_valves(craft, _run.valves)
	return true
