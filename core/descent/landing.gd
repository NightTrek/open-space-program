extends RefCounted
## A free-site airless descent, offered as ordinary editable velocity nodes.
## The target is a comparison point for the pilot, never a teleport or a
## hidden guidance input. Every powered arc uses the actual solver and fuel.
const Replay = preload("res://core/descent/replay.gd")
const Monitor = Replay.Monitor
const Craft = Replay.Craft
const G = Replay.G
const F = Craft.F
const Drive = Replay.Drive
const Coast = Monitor.Footprint.Coast
# Intermediate shooting aims, not landing criteria. Leave room for a
# separate low-speed pulse to correct the main burn's timing residual.
const HANDOVER_M := 50.0
const SINK_MPS := 4.0


static func _relative(point: Dictionary, spin: Array) -> Array:
	return F.add(point.velocity_mps, F.cross(spin, point.position_m), -1.0)


static func _node(path: Coast, t: float, point: Dictionary, goal: Array) -> Dictionary:
	return G.terms(G.axes(point.position_m, point.velocity_mps), path.epoch_s + t, goal)


static func _departure(ship: Craft, lead_s: float, reading: Dictionary, stop: Callable,
		tangent_mps: Array) -> Dictionary:
	var path := Coast.new()
	if not path.read(ship.state, ship.launch_epoch_s()):
		return G.reject("No orbital solution.")
	var t: float = lead_s + ship.state.partial_tick / float(ship.state.hz)
	var point := path.at(t)
	if not point:
		return G.reject("The release lies beyond this pass.")
	var velocity := _relative(point, path.angular)
	if tangent_mps:
		velocity = F.add(point.velocity_mps, tangent_mps, -1.0)
	if F.norm(velocity) > reading.drive.available_mps:
		return G.reject("The active stage lacks propellant for this release.")
	var node := _node(path, t, point, F.scale(velocity, -1.0))
	var drop := Replay.fly(ship, [node], stop)
	if drop.ok:
		drop.node = node
	return drop


static func _duration(s: Dictionary, drive: Dictionary, speed: float) -> float:
	return Drive.cost(s.mass_kg, speed, drive.exhaust_mps) / drive.flow_kg_s


static func _brake(ship: Craft, reading: Dictionary, stop: Callable) -> Dictionary:
	var path := Coast.new()
	path.read(ship.state, ship.launch_epoch_s())
	var drive: Dictionary = reading.drive
	if drive.flow_kg_s <= 0.0 or drive.thrust_n <= 0.0:
		return G.reject("No usable thrust after departure.")
	var impact: Dictionary = reading.contact
	var g: float = ship.state.environment.mu / (path.radius_m * path.radius_m)
	var speed: float = impact.track.speed_mps
	var duration := _duration(ship.state, drive, speed)
	var t: float = impact.time_s - duration - drive.spool_s
	var adjust := F.ZERO
	var best := {}
	var error := INF
	var gate := maxf(HANDOVER_M, speed/ship.state.hz)
	var early: float = ship.state.partial_tick / float(ship.state.hz)
	var seen := {}
	while t > early and t < impact.time_s:
		var tick := ceili((path.epoch_s + t) * ship.state.hz)
		if seen.has(tick):
			break
		seen[tick] = true
		var point := path.at(t)
		var up := G.unit(point.position_m)
		var velocity := _relative(point, path.angular)
		var down := -F.dot(up, velocity)
		if down <= 0.0:
			break
		var delta := F.add(F.scale(velocity, -1.0), up, g*duration - SINK_MPS)
		var node := _node(path, t, point, F.add(delta, adjust))
		var trial := Replay.fly(ship, [node], stop)
		if trial.get("early", false):
			# Recover from a late first guess. Once a bracket exists,
			# halve it until the controller can represent no new tick.
			t = (t + best.t) * 0.5 if best else maxf(early, t - duration)
			continue
		if not trial.ok:
			return trial
		var cut: Craft = trial.actor
		var measured := Monitor.read(cut)
		if not measured.ok or not measured.contact or measured.gap_m <= 0.0:
			break
		var s := cut.state
		var n := G.unit(s.position_m)
		var v := _relative(s, path.angular)
		# A final axial pulse has a horizontal component whenever the
		# vehicle is tilted. Leave an opposing drift at main cutoff.
		var axis := F.rotate(s.attitude_q, drive.direction)
		var residual := F.add(axis, n, -F.dot(axis, n))
		var trim := sqrt(SINK_MPS*SINK_MPS + 2.0*g*gate)
		var correction := F.add(F.add(F.scale(v, -1.0), n, -SINK_MPS), residual, -trim)
		var miss: float = measured.gap_m - gate
		var score := pow(miss / gate, 2.0) + pow(F.norm(correction) / trim, 2.0)
		if score >= error:
			# Crossing the requested cutoff velocity with a smaller
			# residual can temporarily worsen altitude. Keep the best
			# flight and try the measured velocity correction.
			if not best or F.dot(correction, best.correction) >= 0.0 \
					or F.norm(correction) >= F.norm(best.correction):
				break
		else:
			best = {"ok": true, "actor": cut, "node": node, "t": t, "correction": correction}
			error = score
		# Shifting ignition by dt changes terminal height by approximately
		# -down*dt. The measured residual also includes spool and slew.
		t += miss / down
		adjust = F.add(adjust, correction)
	return best if best else G.reject("No main burn reached free flight above the surface.")


static func _axis(s: Dictionary, drive: Dictionary, t: float) -> Array:
	var turn := F.free_turn(s.attitude_q, s.angular_rps, s.inertia_kg_m2, s.wheel_nms, t)
	var attitude: Array = turn[0] if turn else s.attitude_q
	return F.rotate(attitude, drive.direction)


static func _pulse(ship: Craft, stop: Callable) -> Dictionary:
	var reading := Monitor.read(ship)
	if not reading.ok or not reading.contact or reading.drive.flow_kg_s <= 0.0:
		return G.reject("No powered final approach.")
	var s := ship.state
	var drive: Dictionary = reading.drive
	var path := Coast.new()
	path.read(s, ship.launch_epoch_s())
	var fall: float = reading.contact.time_s
	var g: float = reading.gravity_mps2
	var speed: float = reading.contact.track.speed_mps
	var duration := _duration(s, drive, speed)
	# Initially allow a controller settling interval, plus flow and spool.
	# Subsequent corrections use measured duration, not this seed.
	var lead: float = 1.0 + duration + drive.spool_s
	# Guidance ignites at ceil(epoch * hz). Work in integer ticks so
	# two different floats within one tick cannot close the search early.
	var first := ceili(s.partial_tick)
	var late := ceili(fall*s.hz)
	var trigger := ceili((fall - lead)*s.hz)
	var best := {}
	var error := INF
	var extra := g * lead
	while first < late:
		trigger = clampi(trigger, first, late - 1)
		var t: float = trigger / float(s.hz)
		var point := path.at(t)
		var up := G.unit(point.position_m)
		var axis := _axis(s, drive, t)
		var projection := F.dot(up, axis)
		var down := -F.dot(up, point.velocity_mps)
		if down <= 0.0 or projection <= 0.0:
			break
		var delta := F.scale(axis, (down + extra) / projection)
		var node := _node(path, t, point, delta)
		if ceili(node.epoch_s*s.hz) != s.tick + trigger:
			node.epoch_s = maxf(s.elapsed_s, (s.tick + trigger - 0.5) / float(s.hz))
		var shot := Replay.fly(ship, [node], stop)
		if shot.get("early", false):
			late = trigger
			trigger = first + ((late - first) >> 1)
			continue
		if not shot.ok:
			return shot
		var cut := Monitor.read(shot.actor)
		if not cut.ok or not cut.contact:
			break
		var score: float = cut.contact.track.speed_mps
		if score < error:
			error = score
			best = {"ok": true, "node": node}
		# Advance by the measured stopping distance expressed in
		# ignition ticks. Bisect on overshoot and keep the best replay.
		var step := floori(cut.gap_m * s.hz / down)
		if step < 1:
			break
		first = trigger + 1
		trigger += step
		if trigger >= late:
			trigger = first + ((late - first) >> 1)
		extra -= cut.track.vertical_mps
	return best if best else G.reject("No final pulse completed before contact.")


static func plan(ship: Craft, lead_s: float, stop := Callable()) -> Dictionary:
	var trial := candidate(ship, lead_s, stop)
	return Replay.confirm(ship, trial.nodes, stop) if trial.ok else trial


## A candidate is a shooting intermediate. Only a continuous Replay.confirm
## from the original orbit can produce an offer for the flightline.
static func candidate(ship: Craft, lead_s: float, stop: Callable, tangent_mps := []) -> Dictionary:
	if Replay.cancelled(stop):
		return G.reject("Cancelled")
	if not ship or not ship.state or not is_finite(lead_s) or lead_s < 0.0:
		return G.reject("Choose an active flight and a nonnegative release delay.")
	if (ship.state.elapsed_s + lead_s) * ship.state.hz >= 9223372036854775808.0:
		return G.reject("The release time exceeds the flight clock.")
	var reading := Monitor.read(ship)
	if not reading.ok or reading.status not in ["clear", "approach"]:
		return G.reject("The current flight has no open surface approach.")
	if reading.atmosphere:
		return G.reject("This rehearsal assumes an airless surface.")
	if reading.drive.flow_kg_s <= 0.0 or reading.drive.thrust_n <= 0.0:
		return G.reject("No usable thrust on the active stage.")
	if reading.gravity_mps2 <= 0.0:
		return G.reject("The radial descent model needs local gravity.")
	var actor := ship
	var nodes := []
	if not reading.contact:
		var drop := _departure(actor, lead_s, reading, stop, tangent_mps)
		if not drop.ok:
			return drop
		nodes.append(drop.node)
		actor = drop.actor
		reading = Monitor.read(actor)
	if not reading.ok or not reading.contact:
		return G.reject("The departure did not reach a local surface approach.")
	if reading.gap_m > HANDOVER_M:
		var brake := _brake(actor, reading, stop)
		if not brake.ok:
			return brake
		nodes.append(brake.node)
		actor = brake.actor
	var pulse := _pulse(actor, stop)
	if not pulse.ok:
		return pulse
	nodes.append(pulse.node)
	return {"ok": true, "nodes": nodes, "final_approach": actor}
