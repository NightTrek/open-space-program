"""Closed-form temperatures and independent energy checks in SI units."""
from decimal import Decimal, localcontext
import math


HZ = 120
CAPACITY = (2 * 100, 4 * 150)  # kg times J/(kg K)
PI = Decimal("3.1415926535897932384626433832795028841971693993751")
EXTERNAL = ("absorbed_j", "radiated_j", "phase_j")


def equilibrium(initial):
    return sum(c * t for c, t in zip(CAPACITY, initial, strict=True)) / sum(CAPACITY)


def reference(initial, tick):
    """Solve the temperature difference over the whole interval at once."""
    with localcontext() as ctx:
        ctx.prec = 48
        # Half a metre of each material in series, circular joint radius 0.5 m.
        resistance = (Decimal("0.5") / 120 + Decimal("0.5") / 240) / (PI / 4)
        tau = resistance * math.prod(CAPACITY) / sum(CAPACITY)
        difference = (initial[0] - initial[1]) * (-Decimal(tick) / HZ / tau).exp()
        mean = Decimal(equilibrium(initial))
        return (float(mean + difference * CAPACITY[1] / sum(CAPACITY)),
                float(mean - difference * CAPACITY[0] / sum(CAPACITY)))


def residual(start_k, wall):
    delta = wall["capacity_j_k"] * (wall["temperature_k"] - start_k)
    return math.fsum([delta, -wall["conducted_j"], -wall["absorbed_j"],
                      wall["radiated_j"], wall["phase_j"]])


def measure(initial, tick, pair, mixed=False):
    """Check both ends, including the independent thermometer and counter readings."""
    kelvin = 16 * max(1, tick) * math.ulp(900.0)
    joules = 32 * max(1, tick) * math.ulp(600000.0)
    max_balance = max_temperature = max_transfer = 0.0
    predicted = None if mixed else reference(initial, tick)
    if len(pair) != 2:
        raise ValueError("Expected two wall readings")
    for i, wall in enumerate(pair):
        label = f"part {i + 1}"
        for key in ("temperature_k", "capacity_j_k", "conducted_j", *EXTERNAL):
            value = wall.get(key)
            if type(value) not in (int, float) or not math.isfinite(value):
                raise ValueError(f"{label} invalid {key}")
            if key != "conducted_j" and value < 0:
                raise ValueError(f"{label} negative {key}")
        if wall["capacity_j_k"] != CAPACITY[i]:
            raise ValueError(f"{label} wrong capacity")
        if not mixed and any(wall[key] for key in EXTERNAL):
            raise ValueError(f"{label} external heat in insulated pair")
        error = residual(initial[i], wall)
        if abs(error) > joules:
            raise ValueError(f"{label} energy balance {error:.12g} J exceeds {joules:.4g} J")
        max_balance = max(max_balance, abs(error))
        if predicted is None:
            continue
        delta = wall["temperature_k"] - predicted[i]
        if abs(delta) > kelvin:
            raise ValueError(f"{label} temperature error {delta:.12g} K")
        transfer = CAPACITY[i] * (predicted[i] - initial[i])
        reported = wall["conducted_j"]
        if abs(reported - transfer) > joules or (transfer and transfer * reported <= 0):
            raise ValueError(f"{label} expected {transfer:.12g} J, measured {reported:.12g} J")
        if transfer == 0 and reported != 0:
            raise ValueError(f"{label} invented transfer at zero temperature difference or time")
        max_temperature = max(max_temperature, abs(delta))
        max_transfer = max(max_transfer, abs(reported - transfer))
    if pair[0]["conducted_j"] != -pair[1]["conducted_j"]:
        raise ValueError("Joint transfers must be equal and opposite")
    return max_balance, max_temperature, max_transfer
