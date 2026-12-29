extends RefCounted
## One launch owns the hardware that leaves the pad, including every released
## stage. Selection lives outside this aggregate. Watching a booster never
## stops the payload's guidance program or advances the shared clock twice.
const Craft = preload("res://core/rigid/craft.gd")
const Attitude = preload("res://core/attitude/controller.gd")
const Aircraft = preload("res://core/aeronautics/pilot.gd")
const AIR := "Aircraft  /  "
const AIM := "Attitude  /  "
const Computer = preload("res://core/autopilot/computer.gd")
const BurnQueue = preload("res://core/maneuvers/queue.gd")
const BurnTrack = preload("res://core/astrodynamics/burn_track.gd")
const Placement = preload("res://core/flightline/placement.gd")
const Origins = preload("res://core/astrodynamics/origins.gd")
const History = preload("res://core/flightline/frame_history.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const Plan = preload("res://core/drafting/plan.gd")

var id := 1
var blueprint := {}
var epoch_s := 0.0
var _history: History
var origin := Origins.HOME.duplicate()
var pad := Placement.DEFAULT.duplicate()
var trial_mu: Variant = null
var bodies: Array = []
var events: Array = []
var pilot := Computer.new()
var attitude := Attitude.new()
var aircraft := Aircraft.new()
var burns := BurnQueue.new()
var reason := ""


func _init() -> void:
	aircraft.phase_changed.connect(_air_phase)


func _reject(text: String) -> bool:
	reason = text
	return false


func launch(blueprint_data: Dictionary, epoch: float, site: Dictionary = Origins.HOME,
		placement: Dictionary = Placement.DEFAULT) -> bool:
	if not bodies.is_empty():
		return _reject("Start a separate flight for a new launch.")
	var plan := Plan.new()
	if not plan.restore(blueprint_data):
		return _reject(plan.reason)
	if plan.selected == 0:
		return _reject("Add hardware before rolling out.")
	var field := Origins.environment(site)
	if not field:
		return _reject("Select a known launch site.")
	var point := Placement.resolve(placement)
	if not point:
		return _reject("Check the launch coordinates and true bearing.")
	var craft := Craft.new()
	if not craft.configure_on_surface(plan.resolved(), field, epoch, point.lat_rad, point.lon_rad, point.azimuth_rad):
		return _reject(craft.reason)
	origin = site.duplicate(true)
	pad = point
	blueprint = plan.snapshot()
	epoch_s = epoch
	bodies.append(craft)
	bind_flight_path()
	_record("On runway" if plan.bay == "horizontal" else "On pad", 0.0, 0)
	return true


func primary_key(piece: int) -> Dictionary:
	return _history.key(piece) if _history else {}


func navigation_frame(piece: int, frames: History.Frames.Context, target: Dictionary) -> Dictionary:
	if not _history or piece < 0 or piece >= bodies.size():
		return {}
	return _history.sample(bodies[piece], piece, id, frames, target)


func bind_flight_path(history: History = null) -> void:
	_history = history if history else History.new(origin, trial_mu != null)
	var reference := Reference.new(epoch_s)
	burns.projector = BurnTrack.predict.bind(epoch_s)
	for craft in bodies:
		craft.reference = reference


## Fresh orbital articles are constructed by Pair.prepare from the same
## plans. Keep the assembled hardware rather than configuring it a second time.
func in_formation(plan: Plan, epoch: float, article: Craft) -> bool:
	if bodies or not article or article.state.is_empty() or article.state.elapsed_s != 0.0:
		return _reject("Start a separate flight for a new rehearsal.")
	blueprint = plan.snapshot()
	epoch_s = epoch
	bodies.append(article)
	if not Reference.System.primary(article.state.environment):
		trial_mu = article.state.environment.mu
	bind_flight_path()
	_record("In formation", 0.0, 0)
	return true


static func precedes(a: Dictionary, b: Dictionary) -> bool:
	return a.time < b.time if a.time != b.time else a.body < b.body


func _record(kind: String, time: float, body: int) -> void:
	if kind.begins_with(Reference.PREFIX):
		_history.transition(body, kind)
	var event := {"body": body, "time": time, "kind": kind}
	# A single step can include events from bodies simulated one after the
	# other. Preserve source order for simultaneous events on a single body.
	if events.is_empty() or not precedes(event, events.back()):
		events.append(event)
	else:
		events.insert(events.bsearch_custom(event, precedes, false), event)


func steering_count() -> int:
	return int(pilot.active()) + int(burns.active()) + int(attitude.active()) + int(aircraft.active())


func steering_label() -> String:
	if attitude.target_id:
		return AIM + "Track flight " + str(attitude.target_id)
	return AIM + attitude.mode.capitalize()


func release_attitude() -> void:
	if attitude.active():
		attitude.cancel(bodies[0])
		_record(AIM + "Released", bodies[0].state.elapsed_s, 0)


func _air_phase(status: String, at: float) -> void:
	_record(AIR + status, at, 0)


## A facility is fixed to the launch world. Later editor changes cannot
## move it. An empty value keeps the original equatorial flight path.
func local_pad(article: Craft) -> Dictionary:
	if pad == Placement.DEFAULT or not article:
		return {}
	if primary_key(bodies.find(article)) != origin:
		return {}
	return pad.duplicate()


## Use the same solved sample as the aircraft pilot. A fractional tick
## may still bring an immediate phase change on the next integration.
func _sample_s() -> float:
	var s: Dictionary = bodies[0].state
	return s.tick / float(s.hz)


func release_aircraft() -> void:
	if aircraft.active():
		aircraft.cancel(bodies[0])
		_air_phase("Released", _sample_s())


## Capture the new pilot's stamp only after the previous owner releases
## its actuators, including a burn's throttle or a tracked target's jets.
func take_aircraft(mode: String, options: Dictionary) -> bool:
	var strip := local_pad(bodies[0])
	if steering_count():
		var trial := Aircraft.new()
		if not trial.engage(bodies[0], mode, options, strip):
			return _reject(trial.reason)
		_stop_burn()
		pilot.cancel(bodies[0])
		release_attitude()
		release_aircraft()
	if not aircraft.engage(bodies[0], mode, options, strip):
		return _reject(aircraft.reason)
	_air_phase(aircraft.status, _sample_s())
	reason = ""
	return true


## Only accept a fully validated controller. A manual throttle setting
## survives engagement. An automated burn releases its own throttle.
func take_heading(candidate: Attitude) -> void:
	_stop_burn()
	pilot.cancel(bodies[0])
	release_attitude()
	release_aircraft()
	attitude = candidate
	attitude.refresh(bodies[0])
	_record(steering_label(), bodies[0].state.elapsed_s, 0)
	reason = ""


func guide(target_m: float, heading_deg: Variant = null) -> bool:
	var candidate := Computer.new()
	if not candidate.engage(bodies[0], target_m, heading_deg, local_pad(bodies[0])):
		return _reject(candidate.reason)
	_stop_burn()
	release_attitude()
	release_aircraft()
	pilot = candidate
	_record(pilot.status, bodies[0].state.elapsed_s, 0)
	reason = ""
	return true


func _interruption() -> void:
	if burns.status == "Interrupted":
		var entry: Dictionary = burns.snapshot().history.back()
		_record("Interrupted  /  " + entry.id, entry.ended_s, 0)


func _stop_burn() -> void:
	if burns.active():
		burns.cancel(bodies[0])
		_interruption()


func hand_over() -> void:
	_stop_burn()
	release_attitude()
	release_aircraft()
	pilot.cancel(bodies[0])
	BurnQueue.Drive.neutral(bodies[0])


func berth_event(kind: String, time: float) -> void:
	_record(kind, time, 0)


## Validate an actuator handover before giving up a shared controller.
func accepts(control: String, value: float) -> bool:
	if not is_finite(value):
		return _reject("Use a finite control value.")
	if control == "manual":
		return true
	if control == "stage":
		return bodies[0].state.stage >= 0 or _reject("No remaining stage actions.")
	var probe := BurnQueue.Drive.clone(bodies[0])
	if not probe:
		return _reject("Check the selected vehicle.")
	return probe.command(control, value) or _reject(probe.reason)


func burn(action: String, args: Dictionary) -> bool:
	var craft: Craft = bodies[0]
	if action == "arm" and (pilot.active() or attitude.active() or aircraft.active()):
		# Validate the transfer first. A rejected request leaves both pilot
		# and actuators alone. The real queue stamps the neutral controls.
		var trial := BurnQueue.new()
		if not trial.restore(burns.snapshot(), craft) or not trial.command(craft, action, args):
			return _reject(trial.reason)
		pilot.cancel(craft)
		release_attitude()
		release_aircraft()
	var was_active := burns.active()
	if not burns.command(craft, action, args):
		return _reject(burns.reason)
	if burns.active() and not was_active:
		_record("Maneuvers armed", craft.state.elapsed_s, 0)
	elif was_active and not burns.active():
		_interruption()
		_record("Manual control", craft.state.elapsed_s, 0)
	reason = ""
	return true


func _stage(piece: int) -> bool:
	var body: Craft = bodies[piece]
	var event: int = body.state.stage
	if event < 0:
		return _reject("No remaining stage actions.")
	var tracking := piece == 0 and attitude.active()
	if tracking:
		# A fragment cannot inherit the primary controller's stick.
		Attitude.Drive.steer(body, Craft.F.ZERO)
	var out: Array = body.stage()
	_record("Stage %d" % event, body.state.elapsed_s, piece)
	for fragment in out:
		fragment.command("secure_on_contact", 1.0)
		_history.inherit_frame(bodies.size(), piece)
		_record("Separated", fragment.state.elapsed_s, bodies.size())
		bodies.append(fragment)
	return not tracking or attitude.refresh(body) or _reject(attitude.reason)


func command(piece: int, control: String, value: float) -> bool:
	var craft: Craft = bodies[piece]
	reason = ""
	if not is_finite(value):
		return _reject("Use a finite control value.")
	var takeover := piece == 0 and control != "analysis" and (pilot.active() or burns.active() or aircraft.active())
	if takeover:
		# Check the requested command against the current physical state
		# before cutting thrust or separating any live hardware.
		if not accepts(control, value):
			return false
		_stop_burn()
		pilot.cancel(craft)
		release_aircraft()
		_record("Manual control", craft.state.elapsed_s, piece)
	if piece == 0 and attitude.active() and control in ["manual", "pitch", "roll", "yaw", "damping"]:
		if not accepts(control, value):
			return false
		release_attitude()
	if control == "manual" and piece == 0:
		if not takeover:
			pilot.cancel(craft)
			_record("Manual control", craft.state.elapsed_s, piece)
		return true
	if control == "stage":
		return _stage(piece)
	if not craft.command(control, value):
		return _reject(craft.reason)
	if piece == 0 and attitude.active() and control in ["throttle", "cut", "secure", "release"]:
		return attitude.refresh(craft) or _reject(attitude.reason)
	return true


func _attitude_step(ok: bool) -> bool:
	if not ok:
		return _reject(attitude.reason)
	if not attitude.active():
		_record(AIM + "Released", attitude.released_s, 0)
	return true


func _drive(piece: int, seconds: float, tracking: Callable) -> bool:
	var craft: Craft = bodies[piece]
	var observer := _record.bind(piece)
	if piece == 0 and aircraft.active():
		return aircraft.advance(craft, seconds, observer) or _reject(aircraft.reason)
	if piece == 0 and pilot.active():
		return pilot.advance(craft, seconds, observer, _stage.bind(0)) or _reject(pilot.reason)
	if piece == 0 and burns.active():
		return burns.advance(craft, seconds, observer) or _reject(burns.reason)
	if piece == 0 and attitude.active():
		return _attitude_step(attitude.advance(craft, seconds, observer, tracking))
	return craft.advance(seconds, observer) or _reject(craft.reason)


func _advance_to(piece: int, age_s: float, tracking: Callable) -> bool:
	var craft: Craft = bodies[piece]
	var s := craft.state
	var span: float = age_s * s.hz
	var end := Craft.absolute_tick(span)
	if end < s.tick:
		return _reject("The physical vehicle has not reached that tick.")
	var phase := maxf(0.0, span - end)
	# A remaining fraction converted through seconds can carry a tick
	# past the absolute stop. Give each owner the same physical endpoint.
	if end > s.tick or phase > s.partial_tick:
		var observer := _record.bind(piece)
		if piece == 0 and aircraft.active():
			return aircraft.advance_to_tick(craft, end, phase, observer) or _reject(aircraft.reason)
		if piece == 0 and pilot.active():
			return pilot.advance_to(craft, age_s, observer, _stage.bind(0)) or _reject(pilot.reason)
		if piece == 0 and burns.active():
			return burns.advance_to_tick(craft, end, phase, observer) or _reject(burns.reason)
		if piece == 0 and attitude.active():
			return _attitude_step(attitude.advance_to_tick(craft, end, phase, observer, tracking))
		return craft.advance_to_tick(end, phase, observer) or _reject(craft.reason)
	# The same solved tick can have a slightly smaller reconstructed phase.
	if not craft.finish_interval(age_s):
		return _reject(craft.reason)
	if piece == 0 and aircraft.active():
		return aircraft.advance(craft, 0.0) or _reject(aircraft.reason)
	if piece == 0 and attitude.active():
		return attitude.advance(craft, 0.0) or _reject(attitude.reason)
	if piece == 0 and burns.active():
		# Refresh the active program's save stamp after phase reconciliation.
		return burns.advance(craft, 0.0) or _reject(burns.reason)
	return true


func advance(seconds: float, absolute_age := -1.0, skip_primary := false, tracking := Callable()) -> bool:
	var existing := bodies.size()
	var target: float = bodies[0].state.elapsed_s + seconds
	var piece := 1 if skip_primary else 0
	while piece < bodies.size():
		var craft: Craft = bodies[piece]
		if absolute_age >= 0.0:
			if not _advance_to(piece, absolute_age, tracking):
				return false
		else:
			# Released bodies start at their exact separation instant. They
			# receive only the remainder of this step, even during time warp.
			var interval := seconds if piece < existing else maxf(0.0, target - craft.state.elapsed_s)
			if not _drive(piece, interval, tracking):
				return false
		piece += 1
	reason = ""
	return true


func snapshot() -> Dictionary:
	var out := {"id": id, "blueprint": blueprint.duplicate(true), "epoch_s": epoch_s,
		"pilot": pilot.snapshot(), "burns": burns.snapshot(),
		"bodies": bodies.map(func(craft): return craft.snapshot()), "events": events.duplicate(true)}
	if origin != Origins.HOME or pad != Placement.DEFAULT:
		out.origin = origin.duplicate(true)
	if pad != Placement.DEFAULT:
		out.pad = pad.duplicate()
	if attitude.active():
		out.attitude = attitude.snapshot()
	if aircraft.active():
		out.aircraft = aircraft.snapshot()
	if trial_mu != null:
		out.trial_mu = trial_mu
	return out
