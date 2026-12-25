extends "res://core/navigation/plan.gd"

const Plan = preload("res://core/navigation/plan.gd")
const Geometry = preload("res://core/navigation/geometry.gd")
const Rendezvous = preload("res://core/navigation/rendezvous.gd")


static func relative(ship, target) -> Dictionary:
	return Geometry.relative(ship, target)


static func phasing(ship, target) -> Dictionary:
	return Geometry.phasing(ship, target)


static func _point(ship, at: float) -> Dictionary:
	return {"offset_s": at, "altitude_m": ship.state.altitude_m, "angle_rad": ship.state.angle_rad}


static func _encounter(ship, target, at: float) -> Dictionary:
	var encounter := relative(ship, target)
	encounter.offset_s = at
	encounter.ok = true
	encounter.reason = ""
	return encounter


# Refine a sign change in relative range rate. Reuse an immutable prefix
# of the plan and replay only the last segment down to one engine tick.
static func _minimum(a: Dictionary, b: Dictionary, queue, start: float, length: float) -> Dictionary:
	var lo := 0.0
	var hi := length
	var best := {}
	while hi - lo > Vehicle.DT * 0.5:
		var mid := 0.5 * (lo + hi)
		if mid == lo or mid == hi:
			break
		var copy := Plan.new()
		copy._adopt(queue)
		var ship := Vehicle.new()
		var target := Vehicle.new()
		ship.state = a.duplicate(true)
		target.state = b.duplicate(true)
		copy.advance(ship, mid)
		target.advance(mid)
		var sample := _encounter(ship, target, start + mid)
		if best.is_empty() or sample.distance_m < best.distance_m:
			best = sample
		if sample.closing_mps > 0:
			lo = mid
		else:
			hi = mid
	return best


# Anchor every sample to the original clock. Adding up floating-point
# intervals can stop an otherwise correct transfer one tick before cutoff.
static func _sample(vessel, epoch: Dictionary, offset: float, plan = null) -> void:
	var ticks: float = epoch.partial_tick + offset * HZ
	var whole := Plan._whole_ticks(ticks)
	var fraction := maxf(0.0, ticks - whole)
	if plan:
		plan._advance_to(vessel, epoch.tick + whole, fraction, Callable())
	else:
		Plan._fly_to(vessel, epoch.tick + whole, fraction, Callable())


static func preview(ship, commands: Array, target = null, horizon_s: float = 0.0) -> Dictionary:
	if not is_finite(horizon_s) or horizon_s < 0:
		return {"ok": false, "reason": "The prediction needs a finite future time."}
	var craft = Plan.clone_ship(ship)
	var other = Plan.clone_ship(target)
	if not craft or target != null and not other:
		return {"ok": false, "reason": "Invalid starting orbit."}
	var plan := Plan.new()
	if not plan.set_plan(craft, commands):
		return {"ok": false, "reason": plan.reason}
	var length := maxf(horizon_s, plan.duration_s)
	var path := [_point(craft, 0.0)]
	var closest := _encounter(craft, other, 0.0) if other else {}
	var last := closest
	var at := 0.0
	while at < length:
		var span := minf(length / 128.0, length - at)
		for vessel in [craft, other] if other else [craft]:
			var period: float = vessel.state.orbital_period_s
			if period > 0:
				span = minf(span, period / 24.0)
		if plan.pending():
			var boundary := plan.next_offset_s(craft)
			if boundary > 0:
				span = minf(span, boundary)
		if at + span == at:
			break
		var a: Dictionary
		var b: Dictionary
		var prefix := Plan.new()
		if other:
			a = craft.state.duplicate(true)
			b = other.state.duplicate(true)
			prefix._adopt(plan)
		var next := minf(length, at + span)
		_sample(craft, ship.state, next, plan)
		if not plan.reason.is_empty():
			return {"ok": false, "reason": plan.reason}
		if other:
			_sample(other, target.state, next)
			var sample := _encounter(craft, other, next)
			if sample.distance_m < closest.distance_m:
				closest = sample
			if last.closing_mps > 0 and sample.closing_mps <= 0:
				var minimum := _minimum(a, b, prefix, at, span)
				if not minimum.is_empty() and minimum.distance_m < closest.distance_m:
					closest = minimum
			last = sample
		at = next
		path.append(_point(craft, at))
	return {"ok": true, "reason": "", "final": craft.state, "path": path,
		"nodes": plan.nodes, "burns": plan.burns, "duration_s": length,
		"fuel_kg": plan.fuel_kg, "delta_v_mps": plan.delta_v_mps, "closest": closest}


static func closest_approach(ship, target, seconds: float) -> Dictionary:
	if target == null or ship == target:
		return {"ok": false, "reason": "Select two different vessels."}
	var result := preview(ship, [], target, seconds)
	return result.closest if result.ok else result


static func solve_rendezvous(ship, target, stand_off_m := 1000.0) -> Dictionary:
	var solution := Rendezvous.solve(ship, target, stand_off_m)
	if not solution.ok:
		return solution
	var result := preview(ship, solution.nodes, target)
	if result.ok:
		result.merge(solution, true)
		result.arrival_s = result.duration_s
	return result
