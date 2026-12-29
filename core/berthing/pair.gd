extends RefCounted
## A close-approach session owns the flight updates of its two participants.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const Ports = preload("res://core/berthing/ports.gd")
const Kit = preload("res://core/berthing/kit.gd")
const Drive = preload("res://core/berthing/drive.gd")
const Steering = preload("res://core/berthing/steering.gd")
const Contact = preload("res://core/berthing/contact.gd")
const Joint = preload("res://core/berthing/joint.gd")
const Record = preload("res://core/berthing/record.gd")
const Constraint = preload("res://core/berthing/constraint.gd")
const Phase = preload("res://core/berthing/phase.gd")
const Frames = preload("res://core/berthing/frames.gd")
const NEUTRAL := {"right": 0.0, "up": 0.0, "forward": 0.0, "pitch": 0.0, "roll": 0.0, "yaw": 0.0}
const TUNING := {"controller_hz": 10.0, "position_s": 1.65, "velocity_s": 0.45, "turn_s": 0.9,
	"braking_fraction": 0.46, "arrival_mps": 0.12, "buffer_fraction": 0.0015,
	"restitution": 0.22, "release_j": 8.0}
var primary: Craft
var target: Craft
var prescribed := false
var reason := ""
var _a := {}
var _b := {}
var _mode := "manual"
var _status := "Manual"
var _controls := NEUTRAL.duplicate()
var _events := []
var _initial_kg := 0.0
var _impact_mps := 0.0
var _impulse_ns := 0.0
var _dissipated_j := 0.0
var _tune := TUNING.duplicate()
var _drive := Drive.new()
var _demand := {"valves": {}, "turn": F.ZERO}
var _next_tick := 0
var _hold_m := 0.0
var _detour := 0.0
var _joint := {}
var _clock_offset_s := 0.0


static func demo(fixed := false, setup: Dictionary = {}):
	var pair = new()
	var tug := Kit.blueprint(true).resolved()
	tug.parts[0].fill = setup.get("fill", 1.0)
	var options := setup.duplicate()
	options.prescribed = fixed
	if not pair.prepare(tug, Kit.blueprint(false).resolved(), 0, 0, options):
		return null
	return pair


static func capabilities(craft: Craft, port := 0) -> Dictionary:
	if not craft or craft.state.is_empty():
		return {"ok": false, "reason": "Choose a prepared vehicle.", "ports": []}
	var report := Drive.report(craft, Ports.choose(craft, port))
	report.merge({"ok": true, "reason": "", "ports": ports(craft)})
	return report


static func fittings(blueprint: Dictionary, port := 0) -> Dictionary:
	var body := Craft.new()
	if not body.configure(Kit.resolve(blueprint)):
		return {"ok": false, "reason": body.reason, "ports": []}
	return capabilities(body, port)


func prepare(lead: Dictionary, receiver: Dictionary, primary_port := 0, target_port := 0, setup := {}) -> bool:
	var formation := Kit.formation(lead, receiver, primary_port, target_port, setup)
	if formation.has("error"):
		return _reject(formation.error)
	if setup.get("activate", true):
		Drive.activate(formation.a)
	var options := {"prescribed": setup.get("prescribed", false), "tune": setup.get("tune", {})}
	return bind(formation.a, formation.b, primary_port, target_port, options)


static func ports(craft: Craft) -> Array:
	var out := []
	if not craft or craft.state.is_empty():
		return out
	for fitting in Ports.fittings(craft):
		out.append(Ports.face(craft.state, fitting))
	return out


func _reject(message: String) -> bool:
	reason = message
	return false


func bind(craft: Craft, companion: Variant, primary_port := 0, target_port := 0, settings := {}) -> bool:
	if not craft or craft.state.is_empty() or not companion is Craft or companion.state.is_empty() or companion == craft:
		return _reject("Choose two prepared vehicles.")
	if not Frames.comparable(craft, companion):
		return _reject("The two vehicles need a common frame and gravitational field.")
	var tune := Record.settings(TUNING, settings.get("tune", {}), craft.state.hz)
	if not tune or not settings.get("prescribed", false) is bool:
		return _reject("Check the contact and guidance parameters.")
	var a := Ports.choose(craft, primary_port)
	var b := Ports.choose(companion, target_port)
	if not a or not b:
		return _reject("Choose exposed, enabled docking collars.")
	var destination: Craft = companion
	if settings.get("prescribed", false):
		destination = Craft.new(companion._library)
		if not destination.restore(companion.snapshot()):
			return _reject(destination.reason)
		destination.reference = companion.reference
	prescribed = settings.get("prescribed", false)
	_tune = tune
	primary = craft
	target = destination
	_a = a
	_b = b
	_reset("Manual")
	_joint = {}
	_events = []
	_impact_mps = 0.0
	_impulse_ns = 0.0
	_dissipated_j = 0.0
	_hold_m = 0.0
	_clock_offset_s = target.state.elapsed_s - primary.state.elapsed_s
	_initial_kg = primary.state.burned_kg
	reason = ""
	return true


func snapshot(include_bodies := true) -> Dictionary:
	if not primary:
		return {}
	var program := {"mode": _mode, "status": _status, "controls": _controls, "demand": _demand, "events": _events,
		"initial_kg": _initial_kg, "impact_mps": _impact_mps, "impulse_ns": _impulse_ns, "dissipated_j": _dissipated_j,
		"next_tick": _next_tick, "hold_m": _hold_m, "detour": _detour, "joint": _joint}
	var out := {"schema": Record.SCHEMA, "program": program.duplicate(true), "prescribed": prescribed,
		"tune": _tune.duplicate(), "clock_offset_s": _clock_offset_s, "a": Record.stamp(primary, _a),
		"b": Record.stamp(target, _b)}
	if include_bodies:
		out.primary = primary.snapshot()
		out.target = target.snapshot()
	return out


func restore(raw: Variant, craft: Craft = null, companion: Variant = null) -> bool:
	var pair := Record.read(raw, craft, companion, TUNING, NEUTRAL)
	if not pair:
		return _reject("Check the collars, flight clocks, controls and saved joint.")
	var options := {"prescribed": raw.prescribed, "tune": raw.tune}
	if not bind(pair.a, pair.b, raw.a.fitting.id, raw.b.fitting.id, options):
		return false
	var p: Dictionary = raw.program.duplicate(true)
	_clock_offset_s = raw.clock_offset_s
	_mode = p.mode
	_status = p.status
	_controls = p.controls
	_demand = p.demand
	_events = p.events
	_initial_kg = p.initial_kg
	_impact_mps = p.impact_mps
	_impulse_ns = p.impulse_ns
	_dissipated_j = p.dissipated_j
	_next_tick = int(p.next_tick)
	_hold_m = p.hold_m
	_detour = p.detour
	_joint = p.joint
	return true


func _relative() -> Dictionary:
	var common := Frames.receiver(primary, target)
	var face := Ports.face(common, _b)
	if common.has("acceleration_mps2"):
		face.acceleration_mps2 = common.acceleration_mps2
	return Ports.relative(Ports.face(primary.state, _a), face)


func view() -> Dictionary:
	if not primary:
		return {}
	var v := _relative()
	v.merge(Contact.envelope(v, _tune.buffer_fraction))
	var bank := Drive.capability(primary)
	var back := F.rotate(F.conjugate(primary.state.attitude_q), v.b.normal)
	var brake: float = Drive.authority(bank, back) / primary.state.mass_kg
	v.braking_mps2 = brake
	v.brake_distance_m = 0.0 if v.closure_mps <= 0.0 else (0.5 * v.closure_mps * v.closure_mps / brake if brake > 0 else null)
	v.merge({"mode": _mode, "status": _status, "locked": _mode == "locked", "elapsed_s": primary.state.elapsed_s,
		"impact_mps": _impact_mps, "impulse_ns": _impulse_ns, "dissipated_j": _dissipated_j,
		"used_kg": primary.state.burned_kg - _initial_kg, "fuel_kg": bank.fuel_kg, "thrust_n": primary.state.thrust_n,
		"jet_count": bank.jets.size(), "events": _events.duplicate(true), "controls": _controls.duplicate(),
		"hold_m": _hold_m, "valves": _demand.valves.duplicate(),
		"target_name": target.state.name, "primary_name": primary.state.name, "prescribed": prescribed})
	return v


func _note(kind: String, observer := Callable()) -> void:
	var at: float = primary.state.elapsed_s
	_events.append({"kind": kind, "time_s": at})
	if observer.is_valid():
		observer.call(kind, at)


func command(action: String, args: Dictionary = {}) -> bool:
	if not primary:
		return _reject("First select the two vehicles.")
	if action == "release":
		if _mode != "locked" or args:
			return _reject("Release operates on a joined pair.")
		var push := Contact.impulse(primary, target, _relative(), prescribed, 0.0, _tune.release_j)
		_impulse_ns = push.ns
		_joint = {}
		_reset("Released")
		_note(_status)
		reason = ""
		return true
	if _mode == "locked":
		return _reject("Release the joint to fly independently.")
	var mode := action
	var controls := NEUTRAL.duplicate()
	var v := _relative()
	match action:
		"activate":
			if args or not Drive.activate(primary):
				return _reject("Select a craft with enabled attitude thrusters.")
			mode = "manual"
		"ports":
			if args.size() != 2 or not F.whole(args.get("primary_port")) or not F.whole(args.get("target_port")):
				return _reject("Select a collar on both vehicles.")
			var a := Ports.choose(primary, args.primary_port)
			var b := Ports.choose(target, args.target_port)
			if not a or not b:
				return _reject("Select exposed collars.")
			_a = a
			_b = b
			mode = "manual"
		"thrust", "turn":
			if not args:
				return _reject("Choose one or more axes.")
			var keys := ["right", "forward", "up"] if action == "thrust" else ["roll", "pitch", "yaw"]
			for k in args:
				if k not in keys or not F.number(args[k]) or absf(args[k]) > 1.0:
					return _reject("Use normalized pilot inputs.")
			controls = _controls.duplicate()
			controls.merge(args, true)
			mode = "manual"
		"hold", "retreat":
			if args and (args.size() != 1 or not args.has("gap_m")):
				return _reject("Set the desired gap in metres.")
			var default_gap: float = v.gap_m if action == "hold" else v.gap_m + 2.0 * (v.a.radius_m + v.b.radius_m)
			if not F.number(args.get("gap_m", default_gap)):
				return _reject("Choose a finite standoff distance.")
			_hold_m = args.get("gap_m", default_gap)
		"manual", "guide", "brake":
			if args:
				return _reject("This command takes no extra settings.")
		_:
			return _reject("Unknown docking command.")
	if mode != _mode or action == "ports":
		_note(mode.capitalize())
	if primary.state.controls.throttle > 0.0:
		primary.command("cut")
	_detour = 0.0
	if mode == "guide" and v.gap_m < 0:
		_detour = 1.0 if v.right_m >= 0 else -1.0
	_mode = mode
	_status = mode.capitalize()
	_controls = controls
	_next_tick = primary.state.tick
	reason = ""
	return true


func _reset(status: String) -> void:
	_mode = "manual"
	_status = status
	_controls = NEUTRAL.duplicate()
	_demand = {"valves": {}, "turn": F.ZERO}
	_detour = 0.0
	_next_tick = primary.state.tick


func _quiet(body: Craft) -> void:
	for axis in ["pitch", "roll", "yaw", "damping"]:
		body.state.controls[axis] = 0.0
	body.command("cut")


func _contact(before: Dictionary, dt: float, observer: Callable,
		primary_events: Callable, target_events: Callable) -> void:
	var after := _relative()
	var hit := Contact.crossing(before, after, dt)
	if not hit:
		return
	_reset("Missed")
	if hit.lateral_m <= after.a.radius_m + after.b.radius_m:
		_impact_mps = after.speed_mps
		after.lateral_m = hit.lateral_m
		var envelope := Contact.envelope(after, _tune.buffer_fraction)
		var common := Frames.receiver(primary, target)
		var weld := Joint.prepare(primary, target, prescribed, common)
		if envelope.margin_m > 0.0 and -after.gap_m <= after.capture_m and weld.lost_j <= envelope.capacity_j:
			_quiet(primary)
			if not prescribed:
				_quiet(target)
			_joint = weld
			Frames.latch(weld, primary, target, _clock_offset_s, primary_events, target_events)
			_impulse_ns = Joint.latch(weld, primary, target, prescribed)
			_dissipated_j += weld.lost_j
			_status = "Locked"
			_mode = "locked"
		else:
			var hit_result := Contact.impulse(primary, target, after, prescribed, _tune.restitution,
				0.0, hit.remaining, common)
			_impulse_ns = hit_result.ns
			_dissipated_j -= hit_result.energy_j
			_status = "Rebounded"
	_note(_status, observer)


func _update() -> void:
	var v := _relative()
	if _detour and v.gap_m > 2.0 * (v.a.radius_m + v.b.radius_m):
		_detour = 0.0
	_demand = Steering.solve(primary, v, {"mode": _mode, "controls": _controls, "port": _a,
		"hold_m": _hold_m, "detour": _detour, "tune": _tune})
	var period := maxi(1, roundi(primary.state.hz / _tune.controller_hz))
	_next_tick = primary.state.tick + period


func advance_to(primary_age_s: float, observer := Callable(), primary_events := Callable(),
		target_events := Callable()) -> bool:
	if not primary or not is_finite(primary_age_s) or primary_age_s < primary.state.elapsed_s:
		return _reject("Use a finite forward docking age.")
	return _advance(primary_age_s, true, observer, primary_events, target_events)


# Contact events belong to the pair. Each body's physical events keep
# their original launch-local age and go only to its own observer.
func advance(seconds: float, observer := Callable(), primary_events := Callable(),
		target_events := Callable()) -> bool:
	if not primary or not is_finite(seconds) or seconds < 0.0:
		return _reject("Use a finite forward docking interval.")
	return _advance(seconds, false, observer, primary_events, target_events)


func can_advance(seconds: float, absolute := false) -> bool:
	return not _endpoint(seconds, absolute).is_empty()


# A relative step cannot be reconstructed from its rounded range time.
# Resolve the same endpoint for the fleet check and for the pair itself.
func _endpoint(seconds: float, absolute: bool) -> Dictionary:
	if not primary or not target or not is_finite(seconds):
		return {}
	var s := primary.state
	if absolute and Craft.absolute_tick(seconds * s.hz) < s.tick:
		return {}
	var delta: float = seconds - s.elapsed_s if absolute else seconds
	if delta < 0.0:
		return {}
	for body in [primary, target]:
		if body.state.tick + delta * body.state.hz >= 9223372036854775808.0:
			return {}
	# For fractional relative intervals, preserve the original accumulation
	# order. An integral warp can keep the saved fraction untouched.
	var ticks: float = seconds * s.hz
	var integral: bool = not absolute and ticks == floorf(ticks)
	if not absolute and not integral:
		ticks += s.partial_tick
	var finish := floori(ticks)
	var phase: float = s.partial_tick if integral else ticks - finish
	if not absolute:
		finish += s.tick
	if 1.0 - phase <= 1e-10:
		finish += 1
		phase = maxf(0.0, phase - 1.0)
	# Phase.follow labels the first physical step before applying the
	# fractional offset. A newly launched receiver can start at -1.
	if finish > s.tick and _mode != "locked" and s.hz == target.state.hz \
			and ceili(_clock_offset_s * s.hz) < -s.tick:
		return {}
	# Even a fraction of one tick has to reconcile both final ages.
	if not Phase.can_align(target, finish, phase, s.hz, _clock_offset_s):
		return {}
	return {"tick": finish, "phase": phase}


func _advance(seconds: float, absolute: bool, observer: Callable, primary_events: Callable,
		target_events: Callable) -> bool:
	var endpoint := _endpoint(seconds, absolute)
	if endpoint.is_empty():
		return _reject("The flight clock cannot represent the requested interval.")
	var s := primary.state
	var finish: int = endpoint.tick
	var phase: float = endpoint.phase
	while s.tick < finish:
		if _mode == "locked":
			if not Constraint.advance(_joint, primary, target, finish, prescribed,
					primary_events, target_events, _clock_offset_s):
				return _reject("Check the attached assemblies' flight clocks.")
			_next_tick = _joint.epoch
			break
		if s.tick >= _next_tick:
			_update()
		var before := _relative()
		var end := mini(finish, _next_tick)
		var approach: float = before.closure_mps * (_next_tick - s.tick) / s.hz
		if before.gap_m >= 0.0 and before.gap_m <= approach + before.capture_m:
			end = mini(end, s.tick + 1)
		var first: int = s.tick
		var physical_dt: float = (end - first) / float(s.hz)
		if not _drive.run(primary, _demand, end, primary_events) or s.tick != end:
			return _reject("Could not reach the next approach tick.")
		if not Phase.follow(target, first, end, s.hz, _clock_offset_s, target_events):
			return _reject("Check the receiving vehicle's clock.")
		_contact(before, physical_dt, observer, primary_events, target_events)
	if phase > s.partial_tick and not primary.advance_to_tick(finish, phase, primary_events):
		return _reject("Could not advance the fractional clock.")
	if absolute and not primary.finish_interval(seconds):
		return _reject(primary.reason)
	if not Phase.align(target, s.tick, s.partial_tick, s.hz, _clock_offset_s):
		return _reject("Could not reconcile the receiving vehicle's age.")
	reason = ""
	return true
