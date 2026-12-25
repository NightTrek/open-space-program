# Quiet escape and return coasts

**Pending human review.** This is a numerical implementation of [NAV-03](../04-navigation.md) and [SIM-02](../03-flight.md) in the existing [Vela model](dynamics.md). It adds no time limits, speed limits, stage requirements, new outcomes, fuel or progression rules. The player can fly an open trajectory while another ship makes an interplanetary trip. The free-flight solver still measures motion relative to Vela. The separate journey planner owns transitions between gravitating bodies.

## Reason for the change

An untended escaping vehicle formerly ran one midpoint update per tick. A 102-day advance at 120 Hz needed 1,057,536,000 updates on that vehicle alone. The new implementation solves one vacuum arc to the requested tick or the atmospheric boundary. The last tick before entry and atmospheric flight use the existing flight integrator. A manually depleted stage cuts its throttle, keeping the active stage and any higher stages mounted. A pilot may separate it or issue another command. Automatic guidance keeps its original staging behavior.

## Equations and numerical decisions

All positions and velocities use the nonrotating planar Vela frame in metres and seconds. Use Vela's existing radius of 1,600,000 m, atmospheric boundary of 80,000 m altitude and gravitational parameter μ = 2.4 × 10¹³ m³/s². Let r be the current radius, u and v the outward and tangential speeds, h = rv the signed angular momentum per unit mass, α = 2/r − (u² + v²)/μ the reciprocal semimajor axis, e the eccentricity and q = h²/(μ(1 + e)) the periapsis radius.

[escape.gd](../../core/flight/escape.gd) uses a signed universal anomaly x relative to periapsis. For α > 0, U₁(x) = sin(√α x)/√α. For α < 0 replace sin with sinh and use the square root of the magnitude. At α = 0, U₁(x) = x. The half-angle identity U₂(x) = 2 U₁(x/2)² and U₃(x) = (x − U₁(x))/α give

- √μ t = q x + e U₃(x), with t measured from periapsis.
- r = q + e U₂(x) and u = √μ e U₁(x)/r.
- v = h/r. The inertial angle advances by the signed change in true anomaly, including full revolutions. Radial motion keeps its angle.

The derivative of the time equation is the radius, giving a monotonic bracket. At |α x²| ≤ 1 the series for U₃ avoids cancelling two almost equal numbers. After ten terms the next coefficient is at most 1/23!. At α = 0 it reduces exactly to x³/6. Bisection stops at machine resolution or after 64 refinements for a binary64 result. The bracket uses the linear and cubic bounds and, on hyperbolas, the inverse hyperbolic sine bound. A nonfinite result or a point below the valid vacuum region leaves the state untouched and returns the interval to the existing tick solver.

The solver uses the parabolic limit when |α|r is at most eight binary64 epsilons, accounting for rounding the escape speed and squaring it. Open orbits, radial paths and eccentricities within the fourth root of machine epsilon of unity use the universal solution. The latter is a numerical dispatch point chosen to avoid cancellation near the singular elliptic limit. Ordinary elliptic coasts keep their existing Kepler solver. The atmosphere crossing follows from inverting r = q + e U₂ at the outer boundary, including the return half of a bound radial flight.

## Independent checks

Run `godot --headless -s tests/escape.gd`. The reference rows use 70-decimal-digit arithmetic for 102 days from periapsis q = 1,920,000 m, where escape is exactly 5,000 m/s. Each speed is the binary64 value of the input literal. With e = qv²/μ − 1 and a = q/|1 − e|, solve E − e sin E = t√(μ/a³) for an ellipse or e sinh H − H = t√(μ/a³) for a hyperbola. Use r = a(1 − e cos E) or a(e cosh H − 1) respectively. For the parabolic row solve Barker's equation D + D³/3 = t√(μ/(2q³)), giving r = q(1 + D²) and true anomaly 2 atan D. The suite compares radius, angle, radial speed, tangential speed, energy, angular momentum, forecast type, checkpoint replay and split coasts. Other cases include radial free fall, inbound crossings, retrograde burns, a dry capsule, full atmospheric recovery and an escaping carrier in a fleet with another ship and Loom.

The timing line is an observation. The test checks the number of analytically consumed ticks and the final world state, with no machine-speed requirement. Possible alternatives include broader use of universal variables for ordinary ellipses, or retaining the old numerical coast at substantial cost. To undo the change, revert the vehicle dispatch and throttle treatment and remove the helper. No save schema changed. Review the energy diagnostics near escape and the pilot experience of an empty stage before making any additional gameplay rule.
