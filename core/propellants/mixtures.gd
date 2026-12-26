extends RefCounted
## Resource identities travel with tank IDs. A sealed pack exports one feed.
## Separate-feed motors require each named tank species in their own region.

const PROPELLANTS := {
	"kerolox": {"name": "Kerosene and oxygen", "density_kg_m3": 1025.0, "mixture": {"kerosene": 1.0, "oxygen": 2.6}},
	"methalox": {"name": "Methane and oxygen", "density_kg_m3": 825.0, "mixture": {"methane": 1.0, "oxygen": 3.5}},
	"hydrolox": {"name": "Hydrogen and oxygen", "density_kg_m3": 355.0, "mixture": {"hydrogen": 1.0, "oxygen": 5.6}},
	"mono": {"name": "Storable monopropellant", "density_kg_m3": 1240.0, "mixture": {"mono": 1.0}},
	"solid": {"name": "Composite grain", "density_kg_m3": 1720.0, "mixture": {"grain": 1.0}},
	"jet": {"name": "Jet fuel", "density_kg_m3": 795.0, "mixture": {"kerosene": 1.0}},
	"ethanol": {"name": "Ethanol", "density_kg_m3": 790.0, "mixture": {"ethanol": 1.0}, "role": "fuel"},
	"propane": {"name": "Liquid propane", "density_kg_m3": 510.0, "mixture": {"propane": 1.0}, "role": "fuel"},
	"oxygen": {"name": "Liquid oxygen", "density_kg_m3": 1140.0, "mixture": {"oxygen": 1.0}, "role": "oxidizer"},
	"nitrous": {"name": "Nitrous oxide", "density_kg_m3": 760.0, "mixture": {"nitrous": 1.0}, "role": "oxidizer"},
	"ethanol_nitrous": {"name": "Ethanol and nitrous oxide", "short": "EtOH + N₂O",
		"mixture": {"ethanol": 1.0, "nitrous": 4.5}, "separate": true},
	"ethanol_oxygen": {"name": "Ethanol and oxygen", "short": "EtOH + LOX",
		"mixture": {"ethanol": 1.0, "oxygen": 1.5}, "separate": true},
	"propane_oxygen": {"name": "Propane and oxygen", "short": "C₃H₈ + LOX",
		"mixture": {"propane": 1.0, "oxygen": 3.0}, "separate": true},
	"hydrogen": {"name": "Liquid hydrogen", "density_kg_m3": 70.8, "mixture": {"hydrogen": 1.0}, "role": "fuel"},
	"methane": {"name": "Liquid methane", "density_kg_m3": 423.0, "mixture": {"methane": 1.0}, "role": "fuel"},
	"hydrogen_oxygen": {"name": "Hydrogen and oxygen", "short": "LH₂ + LOX",
		"mixture": {"hydrogen": 1.0, "oxygen": 6.0}, "separate": true},
	"methane_oxygen": {"name": "Methane and oxygen", "short": "CH₄ + LOX",
		"mixture": {"methane": 1.0, "oxygen": 3.2}, "separate": true},
}
const SERIES_RATIO := 1e-3


static func species_name(id: String) -> String:
	match id:
		"grain": return "Composite grain"
		"mono": return "Monopropellant"
		"nitrous": return "Nitrous oxide"
	return id.capitalize()


static func components(prop: String, kg: float) -> Dictionary:
	if not PROPELLANTS.has(prop):
		return {prop: kg}
	var mixture: Dictionary = PROPELLANTS[prop].mixture
	var total := 0.0
	for ratio in mixture.values():
		total += ratio
	var result := {}
	for item in mixture:
		result[item] = kg * mixture[item] / total
	return result


static func accepts(prop: String, tank: String) -> bool:
	var blend: Dictionary = PROPELLANTS.get(prop, {})
	if blend.get("separate", false):
		return blend.mixture.has(tank)
	return not blend.is_empty() and prop == tank


# Thrust follows spool q. The partial-load flow multiplier is
# q * (1 + loss * (1 - q)), with no minimum throttle or start count.
static func flow_factor(q: float, loss: float) -> float:
	return q * (1.0 + loss * (1.0 - q))


# The usual exponential integral loses precision during the final bisection
# of a cold start with very little propellant. Expand around initial spool
# instead. The omitted terms in both averages are below 1e-20 for x < 1e-3.
static func short_integral(motor: Dictionary, dt: float, loss: float) -> float:
	var x: float = dt / motor.a.d.engine.spool_s
	var initial: float = motor.a.r.spool
	var delta: float = motor.target - initial
	# Time averages of (1 - exp(-t/tau)) and its square.
	var first := x * (0.5 + x * (-1.0 / 6.0 + x * (1.0 / 24.0 + x * (-1.0 / 120.0 +
		x * (1.0 / 720.0 - x / 5040.0)))))
	var second := x * x * (1.0 / 3.0 + x * (-0.25 + x * (7.0 / 60.0 + x * (-1.0 / 24.0 +
		x * (31.0 / 2520.0 - x / 320.0)))))
	return dt * (flow_factor(initial, loss) + delta * (1.0 + loss * (1.0 - 2.0 * initial)) * first
		- loss * delta * delta * second)


# Integrate the same response over the actual burn, including start and decay.
# For q(t) = target + delta exp(-t / tau), the quadratic term has both
# exp(-t / tau) and exp(-2t / tau) components.
static func flow_seconds(motor: Dictionary, dt: float) -> float:
	var e: Dictionary = motor.a.d.engine
	var target: float = motor.target
	var loss: float = e.part_load_loss
	var steady := flow_factor(target, loss) * dt
	if e.spool_s == 0.0:
		return steady
	if dt < SERIES_RATIO * e.spool_s:
		return short_integral(motor, dt, loss)
	var delta: float = motor.a.r.spool - target
	var decay := exp(-dt / e.spool_s)
	var transient: float = delta * e.spool_s * (1.0 - decay)
	return maxf(0.0, steady + transient * (1.0 + loss * (1.0 - 2.0 * target)
		- 0.5 * loss * delta * (1.0 + decay)))
