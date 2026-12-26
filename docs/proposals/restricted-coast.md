# Comparing gravitational models on a coast

**Pending human review.** This [detached comparison](../../core/astrodynamics/restricted_coast.gd) follows a massless spacecraft under one primary and a caller-selected set of moving point masses. The live range, burns, atlas, catalogues and saved trajectories remain unchanged. No atmosphere, thrust, nonspherical gravity, terrain or sphere switches enter the comparison.

## Reading a comparison

Use an immutable [frame context](navigation-frames.md), the actual current primary and a state at a common solved epoch. The optional `frame_key` locates both incoming and outgoing coordinates. It defaults to `primary_key`. The time offsets in `times_s` are finite, strictly increasing seconds at or after zero. The job starts at zero even if the first observation is later. Observation times do not set integration steps.

```gdscript
const Restricted = preload("res://core/astrodynamics/restricted_coast.gd")

var frames := Restricted.Frames.vela()
var primary := frames.key("vela")
var moon := frames.key("skein")
var state := {"position_m": position_m, "velocity_mps": velocity_mps, "frame_key": primary}
var result := Restricted.compare(frames, primary, [moon], epoch_s, state,
    [0.0, 1000.0, 4000.0, 5000.0, 6000.0], 0.001, 1e-6, 1e-7, cancel)
if result.ok:
    var observations: Array = result.points
    var encounters: Array = result.approaches
elif result.status == "collision" or result.status == "unresolved":
    var first_contact: Dictionary = result.contact
```

The example requests 1 mm and 1 µm/s **local** integration tolerances and a 100 ns approach bracket. These are example values for a convergence test. The caller chooses all three tolerances, duration and observations. A zero-argument cancellation callback is optional. A detached host owns snapshot identity, worker lifetime, cancellation and stale results. Use deterministic providers that are safe to read concurrently.

- `origin_s` and `date_origin` qualify the clock. Each observation keeps `time_s` separate from the rounded `epoch_s`. The provider receives the epoch and offset separately. Absolute-only callbacks can lose short intervals at late dates.
- `primary_key`, `frame_key` and sorted `perturber_keys` retain the selected edition. Only those bodies contribute gravity and spherical surfaces. A body with zero gravitational parameter can serve as a geometric witness. The same key cannot contribute twice.
- Each point gives `position_m` and `velocity_mps` in the requested frame and the corresponding `two_body` reference at the same instant. The cumulative vector offsets are `delta_position_m` and `delta_velocity_mps`. Their norms are `separation_m` and `speed_difference_mps`. Two equally fast spacecraft heading in different directions have a nonzero velocity difference.
- The reference is the initial [Kepler projection](../../core/projection/coast.gd) extended as a mathematical conic in the fixed primary. It can go below the nominal surface. A singular reference can end the calculation. An empty perturbation list uses the analytic solution directly, including its physical contact time.
- `ok` means the requested coverage was completed. Inspect `estimated_within_tolerance`, `bounded_motion` and the error diagnostics separately. A `collision` or `unresolved` surface interval returns `ok = false`, the observations through `last_s`, and the limiting `contact`. An `invalid`, `unavailable`, `precision` or `cancelled` request returns a reason and empty observations.

## Equations and coordinate conventions

Let **r** point from primary to spacecraft, **d** from primary to a perturbing body, and μ be that body's gravitational parameter. Each field contribution is

```
T(μ,r,d) = μ [(d − r)/|d − r|³ − d/|d|³]
r″ = −μ₀ r/|r|³ + Σ T(μᵢ,r,dᵢ)
```

The second term of T subtracts the acceleration the same mass gives the primary. The [field](../../core/astrodynamics/restricted_field.gd) uses the supplied relative ephemerides without feeding the spacecraft back into their evolution. The primary is assumed to accelerate under the selected masses. An independently prescribed ephemeris can be inconsistent with that acceleration. Translating an observation keeps the dynamics fixed. Reselecting a different physical primary can change the model. The inclined equal-mass binary test has a stationary barycentre and known accelerations, so the two formulations agree there.

For a distant perturber, evaluating T by subtracting two almost equal accelerations discards the tide. With k = |d − r| / |d| and q = r·(r − 2d)/|d|², compute k³ − 1 as q(3 + 3q + q²)/(1 + k³). The equivalent numerator −r − (k³ − 1)d keeps a small differential acceleration. In the near field the direct form avoids cancellation at d ≈ r. The switch at |r| = |d|/2 only chooses the better-conditioned arithmetic. The public `tide_mps2(mu, position_m, perturber_m)` exposes this calculation.

Encke's method writes r = R + δ for the analytic conic R. Integrate δ″ = T(μ₀,δ,−R) + Σ T(μᵢ,r,dᵢ) with compensated summation and a zero initial deviation. A separate displacement remains measurable even when adding it to a large position rounds back to the same value.

## Accuracy and approach diagnostics

The [Dormand–Prince step](../../core/astrodynamics/restricted_step.gd) uses the fifth-order solution, its fourth-order embedded defect and Shampine's quartic interpolation. The larger of the position and velocity defect ratios controls each trial. The predictor uses the fifth root of that ratio and a 0.9 safety factor. Each accepted full interval advances one mesh in a single step and an independent mesh in two half steps. Both retain their own prior states. Observations use the finer solution.

| Quantity | Interpretation |
| --- | --- |
| `max_local_m`, `max_local_mps` | Largest accepted embedded defect over either mesh. Rejected trials make no physical progress. |
| `mesh_difference_m`, `mesh_difference_mps` | Raw separation of the two numerical solutions at the same elapsed time. |
| `error_estimate_m`, `error_estimate_mps` | Accumulated error indicator for the fine mesh. In the asymptotic fifth-order regime halving the step reduces leading global error by 32, so divide the discrepancy by 31. |
| `max_estimate_m`, `max_estimate_mps` | Largest indicators at completed full steps, published observations and considered nearest readings. Interpolation, unstable motion and roundoff can spoil the asymptotic ratio. |
| `translation_error_m`, `translation_error_mps` | Measured round-trip loss through the chosen primary at the initial epoch. Time zero preserves the supplied vectors. Later states inherit the precision of the translated initial state. |
| `steps`, `rejected`, `evaluations`, `ephemeris_samples` | Accepted paired intervals, discarded trials, force evaluations and perturbing-body state reads. Frame conversions are additional work. |

The trajectory error indicator excludes ephemeris error, coordinate loss, physical model discrepancy and errors shared by both meshes. It is an estimate. A tighter independent comparison is useful near a close pass or unstable orbit.

[Approach diagnostics](../../core/astrodynamics/restricted_approach.gd) give the nearest measured state for the primary followed by each selected body. Vectors are spacecraft minus body, with closing speed positive on approach. A `minimum` brackets a reversal of r·v in relative coordinates. An `endpoint` or `sample` can be the best observation when no isolated minimum was resolved. The `bracket_s` is the actual temporal search width. It excludes trajectory uncertainty. The `ephemeris_uncertainty_m` value sums the position allowances along unmatched frame links. It is null for incomplete bounds.

The solver sizes steps from relative travel. Until a separation halves, the corresponding point gravity is at most four times its initial magnitude. Given a relative acceleration bound A, solve |v|h + Ah²/2 = r/2 for each separation and use the smallest applicable interval. A distant field also admits the tighter Jacobian bound 2μ/ρ³ at minimum distance ρ. A chord between accepted half-step endpoints can hide a complete visit inside a body. Its bending allowance is Ah²/8. Refine possible contacts and stop on the first bracketed surface entry. A possible grazing interval without an interior witness can end the job as `unresolved`.

The diagnostics search reversals on the accepted half steps. They cannot certify every extremum of an arbitrary provider between samples. If a parent edge lacks acceleration bounds, `bounded_motion` is false and the travel and chord checks are estimates. Even with bounds the calculation uses a numerically interpolated spacecraft, an ideal spherical surface and prescribed ephemerides. A nominal clearance is insufficient for a flight safety guarantee.

## Reproducible evidence

[Stock Spire](../../tests/astrodynamics/restricted_spire.gd) flies under guidance to 150 km around Vela. At 420 s, request the existing 120 km Skein proposal and take the state immediately after its impulsive departure. The current patched trajectory reaches its intended periapsis. Under simultaneous Vela and Skein gravity the same state reaches Skein's spherical surface about **5,003.242770 s** after departure. Reducing the initial speed by 10 m/s along the same direction in a disposable copy gives a flyby near **112,416.841 m** altitude after **5,482.740690 s**. These are model comparisons of a coast. No capture command was applied in either trial.

A second solver in the test integrates the full equatorial Cartesian state directly by classical RK4 with 0.5 s and 0.25 s meshes. The largest disagreement between those two references at 5,000 s was 0.67 µm and 1.14 nm/s. The table compares the original departure to the finer independent reference at that time. The velocity tolerance is the numerical position tolerance divided by 1,000 seconds.

| Local position request | Position discrepancy | Velocity discrepancy | Steps accepted / rejected | Force evaluations | Runtime on a shared machine |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 0.1 m | 13.20 mm | 27.51 µm/s | 26 / 13 | 819 | 0.22 s |
| 1 mm | 0.276 mm | 0.506 µm/s | 59 / 1 | 1,260 | 0.33 s |
| 10 µm | 2.91 µm | 5.27 nm/s | 151 / 1 | 3,192 | 0.91 s |

Timing varies with hardware, ephemeris, observed span and requested precision. The [inclined binary](../../tests/astrodynamics/restricted_binary.gd) has an analytic triangular Lagrange trajectory. Its unstable two-period run accumulated 22.455 mm of position error at a 1 mm local request. The paired meshes estimated 22.126 mm and flagged the discrepancy. [Rapid passages](../../tests/astrodynamics/restricted_passages.gd) include two impacts and a 1 mm clearance inside a single 120 Hz tick at epoch 2⁵³ s. [Control cases](../../tests/astrodynamics/restricted_coast.gd) check a 2⁻⁶⁴ differential displacement and analytic conics through 9,000,000.125 s. [Isolation checks](../../tests/astrodynamics/restricted_guards.gd) exercise identical physical parameters in independent editions, missing samples and concurrent cancellation.

Run `python3 tools/verify.py --phase-timeout 0 --suite restricted_coast` followed by `python3 tools/check.py --phase-timeout 0 --suite SUITE` with `restricted_binary`, `restricted_passages`, `restricted_guards` and `restricted_spire`.

Human review is pending for the physical primary convention, choice of perturbers, accuracy indicators, collision interpretation and any future player-facing use. Alternatives include a mutually consistent barycentric ephemeris and direct integration in a common inertial frame, or periodic changes of the reference conic for long excursions. Matching flight dynamics, redesigning transfer targeting and migrating saved paths require independent evidence before any default could change.
