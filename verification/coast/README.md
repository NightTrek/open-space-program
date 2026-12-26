# Unpowered coasts · NAV-03

A reversed velocity can leave the speed and energy perfectly plausible while sending a ship the wrong way. Even matching energy and angular momentum leaves the phase along an orbit undetermined. This experiment checks both invariants **and** the timed position and velocity.

## Reproduce

Run from a trusted checkout with Python 3.10+ and Godot 4.7.2. Set `GODOT` or pass `--godot` to choose the editor. The experiment uses disposable copies of the game core and a synthetic single-pod craft.

```sh
python3 -B verification/coast/test_check.py
python3 -B verification/coast/check.py --json
python3 -B verification/coast/check.py --mutant
python3 -B verification/coast/check.py --edge --json
```

* The ordinary report includes the negative control and a separate, informational study near the solver switch. Omit `--json` for indented output.
* `--mutant` reverses the elliptic solver's returned velocity in a temporary copy. Its first discrepancy must give exit 1 and `FAIL circle.quarter.velocity_y expected -2048 m/s, observed 2048 m/s, absolute error 4096 m/s`. At that point the x component of angular momentum changes from −2³¹ to +2³¹ m²/s. The check requires a successful Godot process and complete, finite measurements at both phases that pass when the reversal is undone. Missing data, script errors and crashes give exit 2.
* `--edge` also applies the study's diagnostic threshold to the exit status. It emits the full report before exiting 1 for a measured exceedance. See the [transition results](#solver-transition-study) below.

All thresholds here belong to this optional experiment. Any proposal to use them as a project requirement would need human review.

## Exact claims

Work in primary-relative, nonrotating inertial coordinates with a fixed centre, constant μ > 0 and radius r = |p| > 0. Take a connected interval of twice continuously differentiable motion governed by p′ = v and v′ = −μp/r³. Split the analysis at burns, drag, contact, changes of primary or any other force or discontinuity. Never compare the two ends of such a transition under this model.

**Continuous flow.** Specific energy is ε = v·v/2 − μ/r in J/kg and specific angular momentum is the signed vector h = p × v in m²/s. Differentiating r² = p·p gives rr′ = p·v. Put k = μ/r³. Then

```text
ε′ = v·(−kp) + krr′ = 0
h′ = v × v + p × (−kp) = 0.
```

Both quantities are constant by the mean value theorem applied componentwise. This includes radial motion with h = 0 and escape at ε = 0, up to any singularity.

**Exact elliptic transfer.** For any scalar transfer `p₁ = f p₀ + g v₀`, `v₁ = df p₀ + dg v₀`, bilinearity gives `h₁ = (f dg − g df) h₀`. The following calculation connects this fact and the energy equation with [Orbit.ellipse](../../core/rigid/orbit.gd).

Let a > 0 be the semimajor axis, `n²a³ = μ` with n > 0 and `w = v/(na)`. Set `b = p₀·w₀/a`. The initial dot products are `p₀·p₀ = r₀²`, `p₀·w₀ = ab` and `w₀·w₀ = 2a/r₀ − 1` by the definition `ε₀ = −μ/(2a)`. Assume an exact anomaly increment x, with `s = sin x`, `c = cos x`, `d = 1 − c` and reduced mean increment `m = x + bd − (1 − r₀/a)s`. Define

```text
r₁ = r₀c + a(d + bs) > 0
A = r₀ − ad       B = abd + r₀s = a(m − x + s)       C = r₁ − ad
p₁ = (A/r₀)p₀ + B w₀
w₁ = −(as/(r₀r₁))p₀ + (C/r₁)w₀.
```

Substituting the dot products, clearing positive denominators and using c² + s² = 1 gives three polynomial identities.

```text
AC + asB                           = r₀r₁
r₀A² + 2ABab + B²(2a − r₀)         = r₀r₁²
r₀a²s² − 2a²sCb + C²(2a − r₀)     = r₀r₁(2a − r₁).
```

The first gives unit determinant in (p,w), hence unchanged h after restoring the fixed velocity scale. The second gives |p₁| = r₁. The third gives `w₁·w₁ = 2a/r₁ − 1` and thus ε₁ = −μ/(2a). These identities assume the stated anomaly and radius relations. They leave the computed root, elapsed phase and rounding errors open.

**Finite steps.** A radial kick adds a multiple of p to v. A drift adds a multiple of v to p. Each has unit determinant, so an exact kick–drift–kick preserves h. Energy can change. With μ = 1 m³/s² and a one-second step, take `p = (1,0)` m and `v = (0,2/3)` m/s. The half-kick gives `vₓ = −1/2`, the drift gives `p₁ = (1/2,2/3)` and r₁ = 5/6. The final half-kick gives `v₁ = (−233/250,34/375)`. The z component of h remains 2/3 while ε increases by 81/5000 J/kg. The executable checks this separate case against `Orbit.translate` with zero external increments.

**Optional solver.** With a local Z3 installation, `z3 -smt2 verification/coast/invariants.smt2` checks the [real polynomial algebra](invariants.smt2). The labels `coast-flow`, `coast-area` and `coast-ellipse` each require `sat` for the premises, then `unsat` for a counterexample. `velocity-sign-witness` and `leapfrog-energy-witness` each require `sat`. Differentiation, the transfer's correspondence to source code, root solving and floating-point execution remain outside these obligations.

## What Godot measures

[observe.gd](observe.gd) runs `Orbit.ellipse` directly for a circle starting at (0, 2²⁰, 0) m with velocity (0, 0, −2¹¹) m/s and μ = 2⁴² m³/s². Its period is 512 × 2π s. The exact quarter-turn target is (0, 0, −2²⁰) m with velocity (0, −2¹¹, 0) m/s. The full turn returns to the initial state. Godot receives binary64 times.

For each flight it configures [Craft](../../core/rigid/craft.gd) in vacuum, with no surface or primary transition, and prepares [Coast](../../core/projection/coast.gd) from the starting state. Each `advance_to_tick` must preserve the initial coast anchor. It rejects thrust, fuel use, air loads and contact. At every observation, the script reads the live state and the map prediction at the same solved time, round-trips the craft snapshot through Godot bytes, verifies restored position, velocity, epoch and pending 0.375 tick, then continues with that restored craft. This exercises an uninterrupted coast with a retained anchor. It does not test disk durability or repeated re-anchoring.

[check.py](check.py) specifies all starting vectors and sample ticks. Divide the reported ticks by 120 for seconds. Initial states, observations and the craft's energy readout cross the process boundary as binary64 bits.

| Ordinary trials | Observation times |
| --- | --- |
| Circle, nearly circular | Tick 1 and nearest ticks to ¼, ½, 1 and 3⅛ circular periods |
| Inbound ellipse with e ≈ 0.64348, inclined retrograde ellipse with all three h components nonzero and hₓ > 0 (north is −X) | Same fractions of each orbit's own period plus tick 1 |
| Slightly bound, parabolic, slightly unbound, inbound hyperbolic flyby and radial escape | 1/120, 512, 8,192, 86,400 and 8,812,800 s |

At radius 2²¹ m the transverse escape speed is exactly 2¹¹ m/s. Perturbing its magnitude by ±2⁻²⁰ m/s gives initial ε near ±0.001953125 J/kg. Exact escape has ε = 0. Radial escape also has h = 0. [test_check.py](test_check.py) checks the reference against the exact outward solution `(r/r₀)^(3/2) = 1 + 3|v₀|t/(2r₀)`. At 573,440/120 s the radius quadruples and the speed halves. Reversing only this velocity preserves both invariants while failing the timed state check.

## Independent numerical comparison

[reference.py](reference.py) integrates Cartesian acceleration directly in 56-digit decimal arithmetic. For a step of duration Δ, introduce z from 0 to 1 and expand `P(z) = Σ Pᵢ zⁱ` with `P₀ = p` and `P₁ = Δv`. Write `Q = P·P` and `W = Q^(−3/2)`. From `2QW′ = −3Q′W` and `P″ = −μΔ²PW`,

```text
W₀ = 1/(Q₀ √Q₀)
Wₙ = −Σ(j=1..n) (2n+j) Qⱼ Wₙ₋ⱼ / (2n Q₀)             for n > 0
Pₙ₊₂ = −μΔ² Σ(j=0..n) Pⱼ Wₙ₋ⱼ / ((n+1)(n+2)).
```

Evaluate P and P′/Δ at z = 1. Use the smaller of the remaining duration and `min(√(r³/μ), r/|v|)/k`. The reference uses degree 32 and k = 16. Repeat with degree 26 and k = 12. This tests convergence within the same method. The method is independent of the game's anomaly solvers. Agreement cannot rule out a common error or prove a global error bound.

`max_abs` gives absolute errors. Position and velocity compare with the finer integration. Energy and the **vector** h compare with the initial invariants. `readout_j_kg` separately tests the craft's reported energy. `reference` reports fine versus coarse state distances and the fine integration's invariant drift. Vector errors are Euclidean distances. No error divides by ε or h.

The diagnostic allowance is 2⁻⁴¹ times the scale below (2,048 times binary64 spacing at one). The reference checks use 2⁻⁶⁴ times the same scales. The separate one-step witness uses one SI unit per scale. These choices flag discrepancies for investigation without implying an accuracy guarantee.

| Quantity | Scale |
| --- | --- |
| Position, speed | Greater of the initial and comparison magnitudes in m or m/s |
| Specific energy | Greater of μ/r₀ and v₀·v₀/2 in J/kg |
| Specific angular momentum | r₀ times initial speed in m²/s |

## Solver transition study

The four additional ellipses start at the circular test position with speed `2¹¹ √(2 − d)` m/s, giving e ≈ 1 − d. The values of d are 2⁻¹³ ± 2⁻²⁴, 2⁻¹² and 2⁻¹⁰. They straddle the original `Escape.HIGH_E` switch. The ordinary report retains the 30 ticks, first discrepancy, per-field peak ticks and count of individual exceedances for each ellipse. Multiple metrics can flag a single observation. Invalid data and a reference disagreement always fail the run.

On Godot 4.7.2 at revision `7022a8aa`, `just_below` first exceeded the energy allowance at tick 1 with 3.3553 × 10⁻⁶ J/kg. At tick 7,680 (64 s), position error reached 0.84844 mm and energy drift reached 0.0066582 J/kg. `just_above` stayed within the allowances. On identical inputs in disposable copies, changing only the elliptic root stopping residual from 10⁻¹⁴ to 10⁻²⁴ reduced the 64 s position error to 0.38 µm. Replacing only `1 − cos x` in the final coefficients with `2 sin²(x/2)` reduced the tick 1 energy drift to 8.67 × 10⁻¹⁰ J/kg. These observations point to two sensitivities inside the chosen elliptic solve. The experiment leaves flight code unchanged.
