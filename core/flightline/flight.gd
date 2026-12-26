extends RefCounted
## One launch owns the hardware that leaves the pad, including every released
## stage. Selection lives outside this aggregate. Watching a booster never
## stops the payload's guidance program or advances the shared clock twice.
const Craft = preload("res://core/rigid/craft.gd")
const Attitude = preload("res://core/attitude/controller.gd")
const AIM := "Attitude  /  "
const Computer = preload("res://core/autopilot/computer.gd")
const BurnQueue = preload("res://core/maneuvers/queue.gd")
const BurnTrack = preload("res://core/astrodynamics/burn_track.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const Plan = preload("res://core/drafting/plan.gd")

var id := 1
var blueprint := {}
var epoch_s := 0.0
var trial_mu: Variant = null
var bodies: Array = []
var events: Array = []
var pilot := Computer.new()
var attitude := Attitude.new()
var burns := BurnQueue.new()
var reason := ""


func _reject(text: String) -> bool:
	reason = text
	return false


func launch(blueprint_data: Dictionary, epoch: float) -> bool:
	if not bodies.is_empty():
		return _reject("Start a separate flight for a new launch.")
	var plan := Plan.new()
	if not plan.restore(blueprint_data):
		return _reject(plan.reason)
	if plan.selected == 0:
		return _reject("Add hardware before rolling out.")
	var craft := Craft.new()
	if not craft.configure(plan.resolved()):
		return _reject(craft.reason)
	blueprint = plan.snapshot()
	epoch_s = epoch
	bodies.append(craft)
	bind_flight_path()
	_record("On runway" if plan.bay == "horizontal" else "On pad", 0.0, 0)
	return true


func bind_flight_path() -> void:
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
	var event := {"body": body, "time": time, "kind": kind}
	# A single step can include events from bodies simulated one after the
	# other. Preserve source order for simultaneous events on a single body.
	if events.is_empty() or not precedes(event, events.back()):
		events.append(event)
	else:
		events.insert(events.bsearch_custom(event, precedes, false), event)


func steering_count() -> int:
	return int(pilot.active()) + int(burns.active()) + int(attitude.active())


func steering_label() -> String:
	if attitude.target_id:
		return AIM + "Track flight " + str(attitude.target_id)
	return AIM + attitude.mode.capitalize()


func release_attitude() -> void:
	if attitude.active():
		attitude.cancel(bodies[0])
		_record(AIM + "Released", bodies[0].state.elapsed_s, 0)


## Only accept a fully validated controller. A manual throttle setting
## survives engagement. An automated burn releases its own throttle.
func take_heading(candidate: Attitude) -> void:
	_stop_burn()
	pilot.cancel(bodies[0])
	release_attitude()
	attitude = candidate
	attitude.refresh(bodies[0])
	_record(steering_label(), bodies[0].state.elapsed_s, 0)
	reason = ""


func guide(target_m: float, heading_deg: Variant = null) -> bool:
	var candidate := Computer.new()
	if not candidate.engage(bodies[0], target_m, heading_deg):
		return _reject(candidate.reason)
	_stop_burn()
	release_attitude()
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
	if action == "arm" and (pilot.active() or attitude.active()):
		# Validate the transfer first. A rejected request leaves both pilot
		# and actuators alone. The real queue stamps the neutral controls.
		var trial := BurnQueue.new()
		if not trial.restore(burns.snapshot(), craft) or not trial.command(craft, action, args):
			return _reject(trial.reason)
		pilot.cancel(craft)
		release_attitude()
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
		_record("Separated", fragment.state.elapsed_s, bodies.size())
		bodies.append(fragment)
	return not tracking or attitude.refresh(body) or _reject(attitude.reason)


func command(piece: int, control: String, value: float) -> bool:
	var craft: Craft = bodies[piece]
	reason = ""
	if not is_finite(value):
		return _reject("Use a finite control value.")
	var takeover := piece == 0 and control != "analysis" and (pilot.active() or burns.active())
	if takeover:
		# Check the requested command against the current physical state
		# before cutting thrust or separating any live hardware.
		if not accepts(control, value):
			return false
		_stop_burn()
		pilot.cancel(craft)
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


func _drive(piece: int, seconds: float, tracking: Callable) -> bool:
	var craft: Craft = bodies[piece]
	var observer := _record.bind(piece)
	if piece == 0 and pilot.active():
		return pilot.advance(craft, seconds, observer, _stage.bind(0)) or _reject(pilot.reason)
	if piece == 0 and burns.active():
		return burns.advance(craft, seconds, observer) or _reject(burns.reason)
	if piece == 0 and attitude.active():
		if not attitude.advance(craft, seconds, observer, tracking):
			return _reject(attitude.reason)
		if not attitude.active():
			_record(AIM + "Released", attitude.released_s, 0)
		return true
	return craft.advance(seconds, observer) or _reject(craft.reason)


func _advance_to(piece: int, age_s: float, tracking: Callable) -> bool:
	var craft: Craft = bodies[piece]
	var s := craft.state
	var remaining: float = age_s * s.hz - s.tick - s.partial_tick
	if remaining > 0.0 and not _drive(piece, remaining / s.hz, tracking):
		return false
	if not craft.finish_interval(age_s):
		# A large interval can round just below its final boundary. Integrate
		# any outstanding tick with the same controller before reconciliation.
		s = craft.state
		remaining = age_s * s.hz - s.tick - s.partial_tick
		if remaining <= 0.0:
			return _reject(craft.reason)
		if not _drive(piece, remaining / s.hz, tracking):
			return false
		if not craft.finish_interval(age_s):
			return _reject(craft.reason)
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
	if attitude.active():
		out.attitude = attitude.snapshot()
	if trial_mu != null:
		out.trial_mu = trial_mu
	return out
