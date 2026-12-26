extends RefCounted
## Opt-in site targeting. The player fixes the release epoch. Inverse
## ballistic arcs suggest changes to that one burn's tangent velocity.
## Hardware and the ordinary controller determine every endpoint.
const Arc = preload("res://core/descent/arc.gd")
const Landing = preload("res://core/descent/landing.gd")
const Replay = Landing.Replay
const Craft = Landing.Craft
const G = Landing.G
const F = Craft.F


static func _trial(ship: Craft, lead_s: float, velocity: Array, stop: Callable) -> Dictionary:
	var candidate := Landing.candidate(ship, lead_s, stop, velocity)
	if not candidate.ok:
		return candidate
	# Recover the actual first touch from the final-approach copy. Replay
	# the selected schedule from the original flight before returning it.
	var result := Replay.confirm(candidate.final_approach, [candidate.nodes.back()], stop)
	if result.ok:
		result.nodes = candidate.nodes
	return result


static func plan(ship: Craft, lead_s: float, target: Dictionary, stop := Callable(),
		progress := Callable()) -> Dictionary:
	if Replay.cancelled(stop):
		return G.reject("Cancelled")
	if not ship or not ship.state or not is_finite(lead_s) or lead_s < 0:
		return G.reject("Choose an orbit and nonnegative release delay.")
	var s := ship.state
	if (s.elapsed_s + lead_s)*s.hz >= 9223372036854775808.0:
		return G.reject("The release time exceeds the flight clock.")
	var reading := Landing.Monitor.read(ship, target)
	if not reading.ok or not reading.site:
		return G.reject("Mark the intended landing site first.")
	if reading.status != "clear":
		return G.reject("Site targeting starts on an orbit clear of the surface.")
	if reading.atmosphere:
		return G.reject("This rehearsal assumes an airless surface.")
	# Maneuver epochs and touchdown receipts are launch ages. The
	# rotating destination and its release plane use absolute samples.
	var origin := ship.launch_epoch_s()
	var path := Landing.Coast.new()
	if not path.read(s, origin):
		return G.reject("No orbital solution.")
	var point := path.at(lead_s + s.partial_tick/float(s.hz))
	var arc := Arc.new()
	if not arc.prepare(point, s.environment, reading.site, origin + (s.elapsed_s + lead_s)):
		return G.reject("No local descent arc for the proposed release.")
	var velocity: Array = arc.seed().velocity_mps
	var best := {}
	var error := INF
	var trials := 0
	while true:
		var shot := _trial(ship, lead_s, velocity, stop)
		if not shot.ok:
			if not best or Replay.cancelled(stop):
				return shot
			break
		trials += 1
		var distance: float = arc.miss(shot.site, origin + shot.arrival_s).distance_m
		if progress.is_valid():
			progress.call(trials, minf(error, distance))
		if distance >= error:
			break
		error = distance
		best = shot
		var change := arc.correction(shot.site, origin + shot.arrival_s)
		if F.norm(change) <= Replay.Queue.Pilot.ACCURACY_MPS:
			break
		velocity = F.add(velocity, change)
	if not best:
		return G.reject("No physical approach to this mark at the chosen epoch.")
	var result := Replay.confirm(ship, best.nodes, stop)
	if result.ok:
		result.target = arc.target
		result.miss = arc.miss(result.site, origin + result.arrival_s)
		result.trials = trials
	return result
