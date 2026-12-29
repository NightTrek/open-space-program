extends RefCounted
## Flight director for one existing rigid aircraft. No staging, pose
## changes, synthetic forces or secondary simulation clock.
signal phase_changed(status: String, elapsed_s: float)
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const AirData = preload("res://core/aeronautics/air_data.gd")
const Course = preload("res://core/aeronautics/course.gd")
const Record = preload("res://core/aeronautics/record.gd")
const Readings = preload("res://core/aeronautics/readings.gd")
const Surfaces = preload("res://core/aeronautics/surfaces.gd")
const Trim = preload("res://core/aeronautics/trim.gd")
var _run := {}
var _wing := {}
var status := "Manual"
var reason := ""
var released_s := -1.0
var mode: String:
	get: return _run.get("mode", "")


func active() -> bool:
	return not _run.is_empty()


## A range can check all active owners before moving any vehicle.
func matches(craft: Craft) -> bool:
	return active() and craft != null and not craft.state.is_empty() and Record.matches(_run.stamp, craft.state)


func _reject(message: String) -> bool:
	reason = message
	return false


func engage(craft: Craft, request: String, options := {}, pad := {}) -> bool:
	if not craft or craft.state.is_empty() or request not in Course.MODES:
		return _reject("Choose a prepared vehicle and a flight path.")
	var settings := Course.settings(options, craft.state.environment, pad)
	if not settings:
		if pad and not Course.Runway.from_pad(craft.state.environment, pad):
			return _reject("Select a surface with a valid runway position and bearing.")
		return _reject("Use finite settings, positive airspeeds and a descending approach angle.")
	_wing = AirData.profile(craft)
	var s := craft.state
	var data := AirData.sample(craft, settings.runway, _wing)
	status = Course.first(request, data)
	_run = Record.create(s, request, settings, status)
	released_s = -1.0
	reason = ""
	return true


func cancel(craft: Craft) -> void:
	if active() and craft and craft.state:
		Surfaces.apply(craft, {"pitch": 0.0, "roll": 0.0, "yaw": 0.0, "damping": 0.0})
		craft._readouts()
	_run = {}
	_wing = {}
	released_s = -1.0
	status = "Manual"
	reason = ""


func _airborne(craft: Craft, data: Dictionary, guide: Dictionary, input: Dictionary) -> void:
	var s := craft.state
	var speed: float = data.airspeed_mps
	var air_climb: float = guide.climb - data.wind_vertical_mps
	if s.tick >= _run.trim_tick:
		var actual := maxf(speed, guide.rotation)
		var trial := Trim.solve(craft, actual, {"gear": guide.gear, "flap": guide.flap,
			"bank_deg": rad_to_deg(data.bank), "climb_mps": air_climb}, _wing)
		_run.trim = {}
		for field in Record.CACHE:
			if trial:
				_run.trim[field] = trial[field]
		_run.trim_tick = s.tick + mini(Record.trim_stride(s), 0x7fffffffffffffff - s.tick)
	var trim: Dictionary = _run.trim
	# When the engine cannot support the chosen path, exchange altitude
	# for airspeed. Close to touchdown let the flare spend kinetic energy.
	if trim and data.g > 0.0 and status not in ["Rotate", "Flare"]:
		var excess: float = (trim.max_n - trim.drag_n) / s.mass_kg
		if speed * excess < air_climb * data.g:
			# Bound the extra nose-down demand by the estimated drag
			# deceleration. A large speed error should not command a dive.
			var drag: float = absf(trim.drag_n) / s.mass_kg
			var correction: float = 0.5 * (speed - guide.speed)
			var recovery := drag * correction / sqrt(drag * drag + correction * correction) if drag > 0 else 0.0
			var sustainable: float = speed * (excess + recovery) / data.g
			air_climb = minf(air_climb, sustainable)
	var gamma := asin(clampf(air_climb / speed, -1.0, 1.0)) if speed > 0 else 0.0
	var pitch: float = gamma + trim.get("alpha", 0.0)
	if trim.get("max_n", 0.0) > 0.0:
		var delta: float = s.mass_kg * 0.50 * (guide.speed - speed) / trim.max_n
		input.throttle = clampf(trim.requested_throttle + delta, 0.0, 1.0)
	var response := Surfaces.new(craft, data.air, guide.flap, guide.gear)
	var axes := response.steer(data, pitch, guide.bank, Record.stride(s) / float(s.hz), status == "Flare")
	input.pitch = axes.x
	input.roll = axes.y
	input.yaw = -axes.z


func _sample(craft: Craft) -> bool:
	var s := craft.state
	var data := AirData.sample(craft, _run.options.runway, _wing)
	var guide := Course.guide(s, data, _run)
	var at: float = s.tick / float(s.hz)
	if guide.phase != status:
		status = guide.phase
		_run.phase = status
		_run.trim_tick = s.tick
		phase_changed.emit(status, at)
	var lit := craft._layout.has_lit_motor()
	var input := {"pitch": 0.0, "roll": 0.0, "yaw": 0.0, "damping": 0.0,
		"gear": guide.gear, "flap": guide.flap, "throttle": 1.0 if lit else 0.0, "brake": 0.0}
	match status:
		"Launch roll":
			if not lit:
				input.brake = s.controls.brake
		"Rollout", "Parked":
			input.throttle = 0.0
			input.brake = 1.0 if status == "Parked" else 0.65
		_: _airborne(craft, data, guide, input)
	if not Surfaces.apply(craft, input):
		return _reject("The surface solution did not produce normalized actuator commands.")
	if status == "Parked":
		released_s = at
		_run = {}
		_wing = {}
	else:
		_run.next_tick = s.tick + mini(Record.stride(s), 0x7fffffffffffffff - s.tick)
	return true


func _same_stage(s: Dictionary) -> bool:
	return s.tick == _run.stamp.tick and s.hz == _run.stamp.hz and s.stage == _run.stamp.stage


func advance(craft: Craft, seconds: float, observer := Callable()) -> bool:
	if not craft or not craft.state or not is_finite(seconds) or seconds < 0:
		return _reject("Choose a prepared aircraft and a finite nonnegative duration.")
	if not active():
		return craft.advance(seconds, observer)
	var s := craft.state
	if not _same_stage(s):
		return _reject("Return to manual control before changing the stage or the aircraft clock.")
	if seconds == 0.0:
		_run.stamp.phase = s.partial_tick
		reason = ""
		return true
	var span: float = seconds * s.hz
	if not is_finite(span) or span >= 9223372036854775808.0:
		return _reject("The duration exceeds the solver clock representation.")
	var whole := floori(span)
	var phase: float = span - whole + s.partial_tick
	if phase >= 1.0 or 1.0 - phase <= 1e-10:
		whole += 1
		phase = maxf(0.0, phase - 1.0)
	if whole > 0x7fffffffffffffff - s.tick:
		return _reject("The requested age exceeds the solver clock representation.")
	var end: int = s.tick + whole
	return _integrate(craft, end, phase, observer)


func advance_to_tick(craft: Craft, end: int, phase: float, observer := Callable()) -> bool:
	if not craft or not craft.can_advance_to_tick(end, phase):
		return _reject("Choose a valid forward flight tick.")
	reason = ""
	if not active():
		return craft.advance_to_tick(end, phase, observer)
	var s := craft.state
	if not _same_stage(s):
		return _reject("Return to manual control before changing the stage or the aircraft clock.")
	if end == s.tick and phase == s.partial_tick:
		return advance(craft, 0.0, observer)
	return _integrate(craft, end, phase, observer)


func _integrate(craft: Craft, end: int, phase: float, observer: Callable) -> bool:
	var s := craft.state
	var whole: int = end - s.tick
	while s.tick < end:
		if s.tick >= _run.next_tick and not _sample(craft):
			return false
		var next := mini(_run.next_tick, end) if active() else end
		if not craft.advance_to_tick(next, phase if next == end else 0.0, observer):
			return _reject(craft.reason)
	if not whole and not craft.advance_to_tick(end, phase, observer):
		return _reject(craft.reason)
	if active():
		_run.stamp = Record.stamp(s)
	reason = ""
	return true


func snapshot() -> Dictionary:
	return _run.duplicate(true)


func view(craft: Craft, draft := {}, pad := {}) -> Dictionary:
	return Readings.view(craft, _run, status, reason, draft, pad)


func restore(data: Variant, craft: Craft) -> bool:
	if not data is Dictionary or not craft or not craft.state or (data and not Record.valid(data, craft.state)):
		return _reject("Check the saved path, controls, trim estimate and vehicle clock.")
	_run = data.duplicate(true)
	_wing = AirData.profile(craft) if active() else {}
	if active():
		for key in ["start_tick", "next_tick", "trim_tick"]:
			_run[key] = int(_run[key])
	status = _run.get("phase", "Manual")
	released_s = -1.0
	reason = ""
	return true
