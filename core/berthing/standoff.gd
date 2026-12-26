extends RefCounted
## Finite transfer to a point fixed in a receiver's rotating collar frame.
## Rehearsal has no control authority. The host can inspect the resulting
## nodes, fly them, then bind the live pair at world_epoch_s.
const Burns = preload("res://core/maneuvers/queue.gd")
const Craft = preload("res://core/rigid/craft.gd")
const Ports = preload("res://core/berthing/ports.gd")
const Frames = preload("res://core/berthing/frames.gd")
const Jets = preload("res://core/berthing/drive.gd")
const G = Burns.G
const F = Craft.F
var _a: Dictionary
var _b: Dictionary
var _gap_m: float
var _launch_s: float
var _offset_s: float
var _cancelled: Callable


static func solve(primary: Craft, receiver: Craft, primary_port: int, target_port: int,
		departure_s: float, travel_s: float, gap_m: float, cancelled := Callable()) -> Dictionary:
	if not primary or not receiver or primary == receiver or not primary.state or not receiver.state:
		return G.reject("Choose two independent vehicles.")
	if not Frames.comparable(primary, receiver):
		return G.reject("The flights need compatible gravitational references.")
	if not is_finite(gap_m) or gap_m < 0:
		return G.reject("Enter a finite distance ahead of the receiving face.")
	var goal := new()
	goal._a = Ports.choose(primary, primary_port)
	goal._b = Ports.choose(receiver, target_port)
	if not goal._a or not goal._b:
		return G.reject("Choose an exposed, enabled collar on each vehicle.")
	goal._gap_m = gap_m
	goal._cancelled = cancelled
	if primary.reference and receiver.reference:
		goal._launch_s = primary.reference.launch_epoch_s
		goal._offset_s = goal._launch_s - receiver.reference.launch_epoch_s
	else:
		# Standalone flights use the chaser's clock as the common epoch.
		goal._offset_s = receiver.state.elapsed_s - primary.state.elapsed_s
	var drive := Burns.Drive.read(primary)
	var result := Burns.Rendezvous.solve(Burns.new(), primary, receiver, departure_s, travel_s,
		cancelled, goal._endpoint)
	if result.ok:
		# Hold only the best rehearsal's working vehicles through selection.
		# Serialize the two arrived bodies once, never a losing trial.
		result.chaser_state = result._actor.snapshot()
		result.receiver_state = result._visitor.snapshot()
		result.guidance = guidance(result._actor, goal._a.id)
		if not result.same_frame:
			result.guidance.notices.append("The vehicles still occupy different gravity frames at handoff.")
		result.erase("_actor")
		result.erase("_visitor")
	result.merge({"primary_port": goal._a.id, "target_port": goal._b.id, "gap_m": gap_m,
		"available_mps": drive.available_mps, "usable_kg": drive.usable_kg, "thrust_n": drive.thrust_n})
	return result


## Project a full cardinal translation onto the enabled jets. The resulting
## moment is advisory. Guidance can trade translation for torque by
## modulating individual valves.
static func guidance(body: Craft, port: int) -> Dictionary:
	if not body or not body.state:
		return G.reject("Choose a prepared vehicle.")
	var local := Ports.choose(body, port)
	var report := Jets.report(body, local)
	var bank := Jets.capability(body)
	var peak := 0.0
	for axis in [Ports.X, Ports.Y, Ports.Z]:
		for sign_value in [-1.0, 1.0]:
			var unit := F.scale(F.rotate(local.get("rotation", F.IDENTITY), axis), sign_value)
			var reaction := F.ZERO
			for jet in bank.jets:
				var demand := maxf(F.dot(jet.unit, unit), 0.0)
				reaction = F.add(reaction, jet.arm, jet.n * demand)
			peak = maxf(peak, F.norm(reaction))
	report.peak_moment_nm = peak
	if peak > bank.wheel_nm:
		report.notices.append("Full translation can induce %.1f N·m against %.1f N·m of wheel torque." % [
			peak, bank.wheel_nm])
	return report


# The queue reports completion at a physical tick boundary. Its last
# receipt becomes available when the next solver step has been requested.
# Choose an interior time on that step so rounding the two launch ages
# selects the nearest independent receiver sample, even after long warps.
func _handoff(s: Dictionary, other: Dictionary) -> float:
	var tick: float = s.tick + 1.0
	var nearest := 0.0
	if other.hz == s.hz:
		var offset: float = _offset_s * s.hz
		nearest = round(offset) - offset
	return _launch_s + (tick + 0.5 * (1.0 + nearest)) / float(s.hz)


func _advance(body: Craft, age: float) -> String:
	var s := body.state
	var ticks: float = age * s.hz
	if not is_finite(ticks) or ticks >= 9223372036854775808.0 or age < s.elapsed_s:
		return "The encounter time is outside this vehicle's flight clock."
	var end := floori(ticks)
	var phase := ticks - end
	if 1.0 - phase <= 1e-10:
		end += 1
		phase = 0.0
	while _cancelled.is_valid() and end - s.tick > 512:
		if _cancelled.call():
			return "Cancelled"
		if not body.advance_to_tick(s.tick + 512):
			return body.reason
	return "" if body.advance_to_tick(end, phase) else body.reason


func _endpoint(a: Craft, b: Craft, when: float, measured: bool) -> Dictionary:
	if not a or not b:
		return G.reject("Unable to isolate the vehicles for rehearsal.")
	var world := _handoff(a.state, b.state) if measured else _launch_s + when
	var age := world - _launch_s
	var other := world - b.reference.launch_epoch_s if b.reference else age + _offset_s
	var error := _advance(b, other)
	if not error and measured:
		error = _advance(a, age)
	if error:
		return G.reject(error)
	var peer := Frames.receiver(a, b) if measured else b.state
	var face := Ports.face(peer, _b)
	var reach := F.scale(face.normal, _gap_m)
	var position := F.add(face.position_m, reach)
	var velocity := F.add(face.velocity_mps, F.cross(face.angular_rps, reach))
	if not F.valid(position) or not F.valid(velocity):
		return G.reject("The requested arrival point exceeds numerical range.")
	if not measured:
		# For the first Lambert arc, assume the two faces are aligned.
		# The corrections below use the actual cutoff attitude and COM.
		var attitude := Ports.compose(Ports.compose(face.rotation, Ports.FLIP), F.conjugate(_a.rotation))
		var arm := F.rotate(attitude, F.add(_a.position_m, a.state.com_m, -1.0))
		return {"ok": true, "position_m": F.add(position, arm, -1.0),
			"velocity_mps": F.add(velocity, F.cross(face.angular_rps, arm), -1.0),
			"environment": b.state.environment}
	var nose := Ports.face(a.state, _a)
	var arrival := Ports.relative(nose, face)
	var a_time: float = a.state.tick / float(a.state.hz)
	var b_time: float = b.state.tick / float(b.state.hz)
	return {"ok": true, "reason": "", "arrival": arrival, "closure_mps": arrival.closure_mps,
		"_actor": a, "_visitor": b,
		"epoch_s": age, "world_epoch_s": world, "receiver_age_s": other, "cutoff_s": when,
		"sample_skew_s": b_time - _offset_s - a_time, "same_frame": a.state.environment == b.state.environment,
		"position_m": position, "velocity_mps": velocity,
		"correction_m": F.add(position, nose.position_m, -1.0),
		"correction_mps": F.add(velocity, nose.velocity_mps, -1.0)}
