extends RefCounted
## An optional launch pilot. Only Craft.command, Craft.stage and Craft.advance
## can affect physical state. The host can intercept staging to retain debris.

const G = preload("res://core/autopilot/guidance.gd")
const Course = preload("res://core/autopilot/course.gd")
const Airless = preload("res://core/autopilot/airless.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const SCHEMA := "vela-guidance/1"
const STAGES := {"launch": "Vertical departure", "turn": "Gravity turn", "shape": "Targeting apoapsis",
	"align": "Align for cutoff", "coast": "Coast to insertion", "insert": "Circularization",
	"departure": "Airless departure", "climb": "Powered ascent", "transfer": "Coast to apoapsis",
	"orient": "Turn for insertion", "match": "Match circular velocity"}
const MANUAL := "Manual"
const COMPLETE := "Orbit established"
const CONTROL_HZ := 10.0
const LEAD_FRACTION := 0.62
var state := {}
var reason := ""
var status := MANUAL


func active() -> bool:
	return state.get("phase", "") in STAGES


func _reject(message: String) -> bool:
	reason = message
	return false


func engage(craft: Craft, target_m: float, heading_deg: Variant = null, pad := {}) -> bool:
	if not craft or craft.state.is_empty():
		return _reject("Prepare a vehicle first.")
	var s: Dictionary = craft.state
	if not _valid_target(s, target_m):
		return _reject("Enter a positive orbital altitude around a gravitating body.")
	if not s.parts.any(func(p): return p.enabled and G.Catalog.get_part(p.part_id).get("engine", {})):
		return _reject("Fit and enable an engine first.")
	if s.fuel_kg <= 0.0:
		return _reject("Load propellant before departure.")
	var airless := Airless.accepts(s)
	var axis := []
	if airless or heading_deg != null or pad:
		if heading_deg == null and not pad:
			heading_deg = 90.0
		var course := Course.resolve(s, heading_deg, craft.launch_epoch_s(), pad)
		if not course:
			if pad and (heading_deg == null or F.number(heading_deg)):
				return _reject("Check the selected pad location and bearing for this world.")
			return _reject("Enter a finite compass heading in degrees.")
		axis = course.normal
		if airless:
			var issue := Airless.issue(Airless.Drive.read(craft))
			if issue:
				return _reject(issue)
	else:
		# The original launch reference and restore path stay identical.
		axis = F.cross(s.position_m, [0.0, 0.0, -1.0])
		if F.norm(axis) == 0.0:
			axis = F.cross(s.position_m, [0.0, 1.0, 0.0])
		if F.norm(axis) == 0.0:
			return _reject("A launch needs a local horizon.")
		axis = F.scale(axis, 1.0 / F.norm(axis))
	state = {"schema": SCHEMA, "phase": "departure" if airless else "launch", "target_m": target_m,
		"next_tick": s.tick, "normal": axis, "align": [], "tick": s.tick, "hz": s.hz, "flying": false}
	reason = ""
	status = STAGES[state.phase]
	return true


func cancel(craft: Craft = null) -> void:
	if craft and not craft.state.is_empty() and active():
		_neutral(craft)
	state = {}
	reason = ""
	status = MANUAL


static func _valid_target(s: Dictionary, value: Variant) -> bool:
	return F.number(value) and value > 0.0 and s.environment.mu > 0.0 \
		and is_finite((s.environment.radius_m + value) * s.environment.mu) \
		and value + s.environment.radius_m > s.environment.radius_m


func _phase(id: String, observer: Callable, at: float) -> void:
	state.phase = id
	status = STAGES[id]
	if observer.is_valid():
		observer.call(status, at)


static func _command(craft: Craft, kind: String, value: float) -> void:
	if craft.state.controls[kind] != value:
		craft.command(kind, value)


func _neutral(craft: Craft) -> void:
	craft.command("cut")
	for key in ["pitch", "roll", "yaw", "damping"]:
		_command(craft, key, 0.0)


func _stop(craft: Craft, observer: Callable, message: String) -> void:
	_neutral(craft)
	state = {}
	reason = message
	status = COMPLETE if message.is_empty() else message
	if observer.is_valid():
		observer.call(status, craft.state.elapsed_s)


func _stage(craft: Craft, callback: Callable) -> bool:
	if craft.state.stage == -1:
		return false
	var old: int = craft.state.stage
	if callback.is_valid():
		if not callback.call():
			return false
	else:
		craft.stage()
	return craft.state.stage != old


func _activate(craft: Craft, observer: Callable) -> bool:
	if state.phase == "launch":
		craft.command("release")
		for key in ["roll", "yaw", "pitch", "damping"]:
			_command(craft, key, 0.0)
		_command(craft, "throttle", 1.0)
		_phase("turn", observer, craft.state.elapsed_s)
	var s: Dictionary = craft.state
	if s.contact_count or s.secured:
		if state.flying:
			_stop(craft, observer, "Surface contact • manual control")
			return false
	elif s.phase != "pad" and s.phase != "runway":
		state.flying = true
	if s.specific_energy >= 0.0:
		_stop(craft, observer, "Escape trajectory • manual control")
		return false
	return true


func _update(craft: Craft, observer: Callable, on_stage: Callable) -> void:
	if not _activate(craft, observer):
		return
	var s: Dictionary = craft.state
	var now: float = s.elapsed_s
	if state.phase in Airless.PHASES:
		var result := Airless.update(craft, state)
		if result.has("stop"):
			_stop(craft, observer, result.stop)
			return
		if state.phase != result.phase:
			_phase(result.phase, observer, now)
		state.next_tick = s.tick + mini(result.ticks, 0x7fffffffffffffff - s.tick)
		return
	var perf := G.performance(s)
	if state.phase != "coast":
		while perf.force <= 0.0 or (s.starved and s.thrust_n == 0.0):
			if not _stage(craft, on_stage):
				_stop(craft, observer, "No usable thrust • manual control")
				return
			s = craft.state
			perf = G.performance(s)
	elif perf.force <= 0.0:
		_stop(craft, observer, "No restart thrust • manual control")
		return
	var f := G.flight(s, state.target_m, state.normal, perf)
	var interval := maxi(1, roundi(s.hz / CONTROL_HZ))
	if state.phase == "turn" and s.altitude_m >= 56000.0:
		_phase("shape", observer, now)
	if state.phase == "shape" and not perf.solid and s.altitude_m >= Craft.O.Flight.ATMOSPHERE_M \
			and s.apoapsis_m != null and s.apoapsis_m >= state.target_m * 0.991:
		var wait: float = f.u / maxf(f.g, 0.001) - f.span * LEAD_FRACTION
		state.align = G.aim(f, PI * 0.5 + maxf(0.0, wait) * f.v / f.r)
		_phase("align", observer, now)
	if state.phase == "coast":
		var left: float = f.u / maxf(f.g, 0.001) - f.span * LEAD_FRACTION
		if left <= 0.0:
			_phase("insert", observer, now)
			_command(craft, "throttle", 1.0)
		else:
			interval = maxi(interval, floori(minf(left, 1.0) * s.hz))
	var aim := []
	match state.phase:
		"turn":
			aim = G.turn(f, s.altitude_m, state.target_m)
		"shape":
			aim = G.hold_apogee(f, state.target_m, perf)
		"align":
			_command(craft, "throttle", 0.35)
			aim = state.align
		"insert":
			if f.v >= f.circular - 0.5 * s.thrust_n / (s.mass_kg * s.hz):
				_stop(craft, observer, "" if s.phase == "orbit" else "Insertion ended below orbit")
				return
			if f.span < 1.2:
				_command(craft, "throttle", clampf((f.circular - f.v) / (1.2 * perf.accel), 0.1, 1.0))
				interval = 1
			aim = G.insert(f, perf)
	if aim:
		var pilot := G.steer(craft.state, aim, perf)
		_command(craft, "pitch", pilot.pitch)
		_command(craft, "yaw", pilot.yaw)
		if state.phase == "align" and pilot.angle < 0.0004 and pilot.spin < 0.0002:
			_neutral(craft)
			_phase("coast", observer, now)
	state.next_tick = s.tick + mini(interval, 0x7fffffffffffffff - s.tick)


func advance(craft: Craft, seconds: float, observer := Callable(), on_stage := Callable()) -> bool:
	return _advance(craft, seconds, false, observer, on_stage)


## Keep an absolute stop in the launch clock. Converting the remaining ticks
## to seconds and back can issue a pilot command just beyond the stop.
func advance_to(craft: Craft, age_s: float, observer := Callable(), on_stage := Callable()) -> bool:
	# A failed stage leaves a stopped pilot with its reason as the saved
	# status. An invalid later age must not replace that stop reason.
	var stopped := not active() and status == reason
	var ok := _advance(craft, age_s, true, observer, on_stage)
	if stopped and not ok:
		reason = status
	return ok


func _advance(craft: Craft, seconds: float, absolute: bool, observer: Callable, on_stage: Callable) -> bool:
	if not craft or craft.state.is_empty():
		return _reject("Prepare a vehicle first.")
	if not absolute and not active():
		return craft.advance(seconds, observer)
	var s: Dictionary = craft.state
	if active() and (state.tick != s.tick or state.hz != s.hz):
		return _reject("Guidance and flight clocks disagree.")
	var span: float = seconds * s.hz
	if not is_finite(span) or span < 0.0 or span >= 9223372036854775808.0:
		return _reject("Use a representable nonnegative flight interval.")
	# Only relative advances inherit the starting phase. Match finish_interval
	# at the upper edge and preserve even the smallest positive phase.
	var end := floori(span)
	var fraction := span - end
	if not absolute:
		fraction += s.partial_tick
	if fraction >= 1.0 or 1.0 - fraction <= 1e-10:
		end += 1
		fraction = maxf(0.0, fraction - 1.0)
	if not absolute:
		if end > 0x7fffffffffffffff - s.tick:
			return _reject("The resulting epoch exceeds the flight clock.")
		end += s.tick
	elif end < s.tick or (end == s.tick and fraction < s.partial_tick):
		return _reject("Flight time cannot move backwards.")
	while active() and (craft.state.tick < end or (fraction > craft.state.partial_tick \
			and craft.state.tick >= state.next_tick)):
		if craft.state.tick >= state.next_tick:
			_update(craft, observer, on_stage)
			if not active() or craft.state.tick >= end:
				break
		s = craft.state
		var boundary := mini(state.next_tick, end)
		if absolute or state.phase in Airless.PHASES:
			if not craft.advance_to_tick(boundary, 0.0, observer):
				return _reject(craft.reason)
		else:
			var step: float = (boundary - s.tick - s.partial_tick) / float(s.hz)
			if not craft.advance(step, observer):
				return _reject(craft.reason)
		state.tick = craft.state.tick
		if state.tick != boundary:
			return _reject("Guidance could not reach the next flight tick.")
	s = craft.state
	if absolute:
		if end == s.tick and fraction == s.partial_tick:
			return true
		return craft.advance_to_tick(end, fraction, observer) or _reject(craft.reason)
	var left: float = (end - s.tick + fraction - s.partial_tick) / float(s.hz)
	return craft.advance(left, observer) if left > 0.0 else true


func snapshot() -> Dictionary:
	return {"schema": SCHEMA, "program": state.duplicate(true), "status": status, "reason": reason}


func restore(raw: Variant, craft: Craft) -> bool:
	if not raw is Dictionary:
		return false
	if raw.is_empty():
		cancel()
		return true
	if raw.size() != 4 or not raw.get("schema") is String or raw.schema != SCHEMA or not raw.get("program") is Dictionary \
			or not raw.get("status") is String or not raw.get("reason") is String:
		return false
	var p: Dictionary = raw.program.duplicate(true)
	if not p.is_empty():
		if not craft or craft.state.is_empty() or p.size() != 9 or not p.get("schema") is String or p.schema != SCHEMA:
			return false
		var s: Dictionary = craft.state
		if not p.get("phase") is String or p.phase not in STAGES or raw.status != STAGES[p.phase]:
			return false
		if not F.whole(p.get("tick")) or not F.whole(p.get("hz")) or not F.whole(p.get("next_tick")):
			return false
		if p.tick != s.tick or p.hz != s.hz or p.next_tick < p.tick:
			return false
		if p.phase in Airless.PHASES and not Airless.accepts(s):
			return false
		if p.phase == "transfer":
			if s.period_s == null or (p.next_tick-p.tick)/float(p.hz) > s.period_s:
				return false
		elif p.next_tick - p.tick > s.hz:
			return false
		if not _valid_target(s, p.get("target_m")) or not p.get("flying") is bool:
			return false
		if not F.valid(p.get("normal")) or absf(F.norm(p.normal) - 1.0) > 1e-9 or not p.get("align") is Array:
			return false
		if p.phase in ["align", "coast", "insert"]:
			if not F.valid(p.align) or absf(F.norm(p.align) - 1.0) > 1e-9:
				return false
		elif not p.align.is_empty():
			return false
		for key in ["tick", "next_tick", "hz"]:
			p[key] = int(p[key])
	elif raw.status != MANUAL and raw.status != COMPLETE and raw.status != raw.reason:
		return false
	state = p
	status = raw.status
	reason = raw.reason
	return true
