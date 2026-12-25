extends RefCounted

# Hohmann transfer between coplanar circular orbits. All inputs in SI.
static func transfer(mu: float, inner: float, outer: float) -> Dictionary:
	if not (is_finite(mu) and is_finite(inner) and is_finite(outer)):
		return {}
	if mu <= 0 or inner <= 0 or outer <= inner:
		return {}
	var a := (inner + outer) * 0.5
	var seconds := PI * sqrt(a * a * a / mu)
	var departure := sqrt(mu * (2.0 / inner - 1.0 / a)) - sqrt(mu / inner)
	var arrival := sqrt(mu / outer) - sqrt(mu * (2.0 / outer - 1.0 / a))
	var lead := PI - seconds * sqrt(mu / outer) / outer
	return {"departure": departure, "arrival": arrival, "seconds": seconds, "lead": lead}


static func fuel_kg(mass: float, dv: float, exhaust: float) -> float:
	return mass * (1.0 - exp(-dv / exhaust))
