extends RefCounted
## Three physical maneuvers between sibling planets. Aim the correction from
## the observed escape and correct its vector from the measured stellar state.
const Interplanetary = preload("res://core/astrodynamics/interplanetary.gd")
const Ejection = Interplanetary.Ejection
const Trial = preload("res://core/astrodynamics/trial.gd")
const Craft = Trial.Craft
const System = Trial.System
const F = Trial.F
const G = Trial.G


static func eject(craft: Craft, start: Dictionary, offer: Dictionary, cancel: Callable) -> Dictionary:
	var node: Dictionary = start.node
	var trial := Trial.ignite(craft, node, offer.nodes[1].epoch_s, cancel)
	if not trial.ok:
		return trial
	var s: Dictionary = trial.cutoff.state
	var epoch: float = start.launch_epoch + s.tick / float(s.hz)
	var escape := Ejection.escape(s.position_m, s.velocity_mps, offer.origin, epoch)
	if not escape:
		return G.reject("The physical ejection did not clear the departure sphere.")
	trial.merge(escape)
	trial.trials = 1
	return trial


static func rehearse(craft: Craft, clock_s: float, offer: Dictionary, tolerance_m: float,
		cancel: Callable) -> Dictionary:
	var start := Trial.prepare(craft, clock_s, offer, cancel)
	if not start.ok:
		return start
	var initial := eject(craft, start, offer, cancel)
	if not initial.ok:
		return initial
	return correct(initial, start.launch_epoch, offer, tolerance_m, cancel)


static func correct(initial: Dictionary, launch_epoch: float, offer: Dictionary, tolerance_m: float,
		cancel: Callable) -> Dictionary:
	if Trial.interrupted(cancel):
		return G.reject("Cancelled")
	var entry: float = initial.hit.epoch_s - launch_epoch
	var central: String = initial.hit.destination
	var meet: float = launch_epoch + offer.encounter_s
	var mid: float = offer.nodes[1].epoch_s
	var dt := mid - entry
	if dt <= 0.0 or Trial.Patch.next(initial.coast, central, initial.hit.epoch_s, dt):
		return G.reject("The departure cannot reach this correction in the stellar frame.")
	var at: Dictionary = initial.coast.at(dt)
	var peri: float = offer.target_altitude_m + System.BODIES[offer.destination].radius_m
	var aim := Interplanetary.aim(at.position_m, at.velocity_mps, launch_epoch + mid, meet, offer.destination, peri)
	if not aim:
		return G.reject("No stellar correction reaches this target sphere.")
	var vector := F.add(aim.launch, at.velocity_mps, -1.0)
	var drive := Trial.Drive.read(initial.cutoff)
	if drive.thrust_n <= 0.0 or F.norm(vector) > drive.available_mps:
		return G.reject("The stellar correction exceeds the active stage budget.")
	var s: Dictionary = initial.cutoff.state
	var trigger := mid - Trial.lead(s, drive, F.norm(vector))
	var ignition: float = ceili(trigger * s.hz) / float(s.hz)
	if ignition < entry:
		return G.reject("The correction would begin before escape.")
	var point: Dictionary = initial.coast.at(ignition - entry)
	var axes := G.axes(point.position_m, point.velocity_mps)
	var trials := 0
	var best := {}
	var error := INF
	var miss := INF
	while true:
		var candidate := G.terms(axes, trigger, vector)
		var trial := Trial.ignite(initial.cutoff, candidate, offer.encounter_s, cancel)
		if not trial.ok:
			return trial
		trials += 1
		var cut: Dictionary = trial.cutoff.state
		if System.primary(cut.environment) != central:
			return G.reject("The ship did not reach the stellar correction.")
		var age: float = cut.tick / float(cut.hz)
		var epoch: float = launch_epoch + age
		var pass_by := Trial.approach(cut, cut.velocity_mps, epoch, offer.destination, offer.arrival_s - age)
		if pass_by and pass_by.coast.events.has("PE"):
			var distance := absf(pass_by.coast.peri_m - offer.target_altitude_m)
			if distance < miss:
				miss = distance
				best = trial
				best.merge(pass_by)
				best.departure = initial
				best.trials = trials
				if miss <= tolerance_m:
					break
		# A physically missed sphere still has a useful velocity residual
		# at cutoff. Solve a fresh Lambert target from the measured point.
		var desired := Interplanetary.aim(cut.position_m, cut.velocity_mps, epoch, meet, offer.destination, peri)
		if not desired:
			break
		var residual := F.add(desired.launch, cut.velocity_mps, -1.0)
		if F.norm(residual) >= error:
			break
		error = F.norm(residual)
		vector = F.add(vector, residual)
	if not best:
		return G.reject("The measured correction missed the arrival sphere or intersected the surface.")
	return best
