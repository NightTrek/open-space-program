extends RefCounted
const Release = preload("res://core/separation/release.gd")
## Impulsive manoeuvres using actual live tanks. Burn durations are reported
## as diagnostics for the limit of the impulse approximation.


static func available(s: Dictionary) -> float:
	var mass: float = s.mass_kg
	var delta := 0.0
	for i in range(s.stage, s.design.stages.size()):
		var part := Release.effective(s, i)
		var fuel: float = s.stage_fuel_kg if i == s.stage else part.fuel_kg
		if part.thrust_n > 0 and fuel > 0:
			delta += part.exhaust_mps * log(mass / (mass - fuel))
		mass -= fuel + part.dry_kg
	return delta


static func _separate(s: Dictionary, dry_kg: float, marker: Dictionary, left: float) -> void:
	if not marker.is_empty():
		Release.route_drop(s, marker, left)
	var jettison: float = dry_kg + s.stage_fuel_kg
	s.mass_kg -= jettison
	s.dropped_kg += jettison
	s.fuel_kg -= s.stage_fuel_kg
	s.stage += 1
	if not marker.is_empty():
		Release.prune(s)
	s.stage_fuel_kg = float(s.design.stages[s.stage].fuel_kg) if s.stage < s.design.stages.size() else 0.0


static func spend(s: Dictionary, dv: float, marker := {}) -> Dictionary:
	var remaining := dv
	var parts := []
	var duration := 0.0
	var used := 0.0
	var dropped: float = s.dropped_kg
	while remaining > 0.0:
		if s.stage >= s.design.stages.size():
			return {}
		var part := Release.effective(s, s.stage)
		if s.stage_fuel_kg <= 0.0 or part.thrust_n <= 0.0:
			_separate(s, part.dry_kg, marker, remaining)
			continue
		var ve: float = part.exhaust_mps
		var fuel: float = s.stage_fuel_kg
		var dv_max := ve * log(s.mass_kg / (s.mass_kg - fuel))
		var applied := minf(remaining, dv_max)
		var burn: float = fuel if applied == dv_max else minf(fuel, s.mass_kg * (1.0 - exp(-applied / ve)))
		var span: float = burn * ve / part.thrust_n
		parts.append({"stage": s.stage, "fuel_kg": burn, "dv_mps": applied, "burn_s": span})
		s.mass_kg -= burn
		s.fuel_kg = maxf(0.0, s.fuel_kg - burn)
		s.stage_fuel_kg -= burn
		s.burned_kg += burn
		used += burn
		duration += span
		remaining -= applied
	return {"stages": parts, "fuel_kg": used, "burn_s": duration, "dropped_kg": s.dropped_kg - dropped}


static func quote(s: Dictionary, plan: Dictionary) -> void:
	var copy := s.duplicate(true)
	plan.available_mps = available(s)
	plan.total_mps = 0.0
	for action in plan.burns:
		plan.total_mps += action.dv_mps
	plan.margin_mps = plan.available_mps - plan.total_mps
	plan.burn_s = 0.0
	for action in plan.burns:
		var result := spend(copy, action.dv_mps)
		if result.is_empty():
			plan.ok = false
			plan.reason = "Short by %.1f m/s. Reduce payload or use a larger upper stage." % maxf(0.0, -plan.margin_mps)
			return
		action.merge(result)
		plan.burn_s += action.burn_s
	plan.fuel_kg = copy.burned_kg - s.burned_kg
	plan.dropped_kg = copy.dropped_kg - s.dropped_kg
	plan.remaining_kg = copy.fuel_kg
	plan.final_mass_kg = copy.mass_kg
