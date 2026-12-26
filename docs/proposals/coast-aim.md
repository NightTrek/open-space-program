# Aiming a hypothetical coast

**Pending human review.** The [scalar search](../../core/astrodynamics/coast_aim.gd) varies one component of an existing [gravity comparison](coast-comparison.md). It returns measured previews. It has no authority to alter flight, schedule a burn, consume fuel or certify a safe arrival.

```gdscript
const Aim = preload("res://core/astrodynamics/coast_aim.gd")
const Chart = preload("res://core/astrodynamics/coast_comparison.gd")

# Capture the same prediction and edition as the open comparison.
var primary := frames.key(prediction.primary)
var path := Chart.snapshot(prediction, primary)
var target := frames.key("skein")
var settings := Chart.defaults(path)
var request := {"axis": "forward", "lower_mps": -14.0, "upper_mps": 0.0, "intervals": 2,
    "target_altitude_m": 120000.0, "altitude_tolerance_m": 0.1, "speed_tolerance_mps": 1e-6}

# On the worker, use detached inputs and thread-safe callbacks.
var report := Aim.solve(frames, path, primary, target, settings, request, cancel, progress)
```

The optional `cancel()` returns a boolean. Optional `progress(trial)` receives a copy after each distinct velocity. The host checks for stale results when the active vessel, edition, prediction or controls change. Keep snapshot segments and ephemeris providers immutable.

## What qualifies

- Signed offsets replace the chosen `forward`, `outward` or `normal` component in m/s. The other components, start, duration, body selection, frame and integration tolerances stay fixed. Preserve the exact start of a scheduled impulse. The post-impulse state can differ greatly from a time rounded down for display.
- `first_approach` is the first measured interior closing-to-opening reversal for the target. It can differ from `closest`, especially when the initial state or a later encounter is nearer. Two-body paths use analytic periapsis or straight-line projection. A flat trace or an interval endpoint alone cannot establish a pass.
- A trial records `offset_mps`, `status`, `matched` and `reason`. Where observed, `time_s` is relative to the forecast origin and `elapsed_s` is relative to the chosen departure. A `contact` records the affected `body_key`. Only `pass` provides a signed `residual_m` equal to measured altitude minus target. A collision, `endpoint` or `unresolved` observation supplies no signed miss.
- Acceptance requires a measured reversal with bounded body motion, resolved surface clearance and `abs(residual_m) + uncertainty_m <= altitude_tolerance_m`. The estimate adds the [mesh error](restricted-coast.md) at the event, the target ephemeris uncertainty, relative speed times the time bracket and a floating-point allowance. It omits modelling errors and cannot guarantee global accuracy. Read the local and accumulated integration warnings as well.
- Check **later hazards** separately. A solved first encounter can precede a collision with any selected body or an unresolved grazing interval. Inspect `selected.later_status`, `comparison.contact`, `comparison.ok` and `comparison.warnings` before presenting a preview. The coast omits later commands, residual thrust, atmospheric forces, terrain and all unselected masses.

## Search and reproducibility

Choose finite ordered speed bounds, a nonnegative altitude, positive tolerances and a positive whole number of intervals. The [search](../../core/astrodynamics/aim_intervals.gd) samples both bounds and the requested subdivisions. Equal bounds request one trial. Opposite signed misses prompt safeguarded secant trials. A sampled turn toward the goal prompts a quadratic vertex trial and interval reduction to seek tangencies or hidden crossings. An adjacent endpoint or contact can prompt bisection from a measured pass. A low pass beside contact with the same target leaves an explicit gap.

The speed tolerance ends refinement of a narrow interval. It does not certify the inferred speed. A sign jump at a change of encounter cannot succeed without a measured altitude match. `outside_bracket` describes the sampled passes. `unresolved` indicates missing measurements, ambiguous clearance, insufficient refinement or a changed replay. No finite grid proves absence or completeness. Change the grid, coverage and integration tolerances to investigate other branches. Invalid requests, invalid comparisons and cancellations expose no selected preview.

A solved report ranks measured `solutions` by distance from the caller's original component, then by signed offset. The search retains all `trials` and counts unresolved trials and intervals separately. `evaluations` excludes the final replay. `force_evaluations` includes the replay. The search uses two regular chart points and repeats the selected offset at the original density. To reproduce it, pass `report.settings` to `Chart.sample` with the same frozen inputs. Compare target, first event time and altitude, then inspect other bodies and later hazards. Repeat with tighter integration requests or an independent propagator.

## Resolving an approach

The comparison passes the selected key to the optional final argument of `Restricted.compare`. [Interior checks](../../core/astrodynamics/restricted_approach.gd) use relative position r, velocity v and acceleration bound A. The slope q = r·v has derivative v² + r·a. A positive lower bound on this derivative allows at most one reversal. A zero also requires |q₀| + |q₁| ≤ h (vₘₐₓ² + rₘₐₓ A) over a span h. When neither test resolves the motion, the search splits spans in time order until the chord deviation bound A h²/8 fits the spatial request. Smaller excursions can escape detection. Surface isolation checks for earlier visits before bisecting an entry, even when a step already ends inside the body. Exact zeros at joins require closing and opening witnesses on opposite sides.

For linear motion the propagator retains the addition residual of position plus velocity times delay until translating the origin. The error allowance includes the scale of both coordinates before subtraction. An apparently sharp pass near a distant origin can therefore remain unresolved. The [precision fixture](../../tests/astrodynamics/aim_precision.gd) checks a 6.706530855 m flyby near 2⁵⁵ m and repeated encounters within one accepted integration step.

## Independent evidence

The [Spire fixture](../../tests/astrodynamics/aim_spire.gd) guides to 150 km around Vela, requests the 120 km Skein transfer at 420 s and starts at its first impulse with Skein as the only perturber. The original departure reaches the spherical surface after 5,003.243 s. Each example uses ten velocity trials plus replay. The 120 km search uses 10,227 force evaluations. Interior checks increased the selected comparison's ephemeris samples from 851 to 902 without changing the measured pass. The [independent fixed-step RK4 control](../../tests/astrodynamics/restricted_spire.gd) integrates the equatorial equations directly and isolates the first radial reversal.

| Requested altitude | Selected forward offset | Elapsed time | Comparison altitude | RK4 at selected offset |
| --- | --- | --- | --- | --- |
| 112,416.840990 m from RK4 at −10 m/s | −9.999998845 m/s | 5,482.740664 s | 112,416.816425 m | 112,416.818266 m |
| 120,000 m | −10.382643686 m/s | 5,491.392722 s | 119,999.948512 m | 119,999.950371 m |

Run `python3 tools/verify.py --phase-timeout 0 --suite coast_aim` and `python3 tools/check.py --phase-timeout 0 --suite SUITE` with `aim_boundaries`, `aim_guards`, `aim_precision` and `aim_spire`. The synthetic fixtures include signed branches, an off-grid tangent, a jump between encounters, a late epoch and an exact step join.

Please review the first-pass convention, ranking, uncertainty allowance, search heuristics and suggested example inputs. Alternatives include selecting a later numbered encounter or comparing independently refined trajectories before offering a preview. No example value sets a gameplay limit.
